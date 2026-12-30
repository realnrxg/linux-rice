#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-only
"""Wallpaper transition maps adapted from Pocket Dots by Diego Malagrida.

https://github.com/diegoMalagrida/pocket-dots/tree/f1480297f2f7b2f806675ee362fbecc5218d5a9a

This adaptation uses ImageMagick for decoding and blur and estimates a
foreground silhouette from simple backdrops in place of model inference.
"""
import fcntl
import hashlib
import json
import os
import re
from pathlib import Path
from random import Random
import struct
import subprocess
import sys
import time
import zlib


CACHE = Path(os.environ.get("XDG_CACHE_HOME") or Path.home() / ".cache").resolve() / "quickshell" / "wallfx"
FIELD_MAX = 640
SD_RANGE = 16
MAP_VERSION = 8

def value_noise(rng, width, height, scale):
    columns = int(width / scale) + 2
    rows = int(height / scale) + 2
    lattice = [[rng.random() for x in range(columns)] for y in range(rows)]

    def weights(length):
        for coordinate in range(length):
            scaled = coordinate / scale
            cell = int(scaled)
            t = scaled - cell
            yield cell, t * t * (3 - 2 * t)

    xs = list(weights(width))
    for y, dy in weights(height):
        top, bottom = lattice[y:y + 2]
        for x, dx in xs:
            a = top[x] * (1 - dx) + top[x + 1] * dx
            b = bottom[x] * (1 - dx) + bottom[x + 1] * dx
            yield a * (1 - dy) + b * dy


def ranked(values, indices):
    """Rank by area so the same fraction of the image arrives each moment."""
    order = [0] * len(values)
    last = max(len(indices) - 1, 1)
    for rank, index in enumerate(sorted(indices, key=values.__getitem__)):
        order[index] = rank * 65535 // last
    return order


def blur(values, width, height, sigma):
    raw = struct.pack(f">{len(values)}H", *values)
    return subprocess.check_output([
        "magick", "-size", f"{width}x{height}", "-depth", "16", "-endian", "MSB",
        "gray:-", "-virtual-pixel", "edge", "-blur", f"0x{sigma}", "gray:-"
    ], input=raw, timeout=5)


def png(path, width, height, rgb):
    def chunk(kind, data):
        return (struct.pack(">I", len(data)) + kind + data
                + struct.pack(">I", zlib.crc32(kind + data)))

    row_bytes = width * 3
    scanlines = b"".join(b"\x00" + rgb[i:i + row_bytes] for i in range(0, len(rgb), row_bytes))
    header = struct.pack(">IIBBBBB", width, height, 8, 2, 0, 0, 0)
    temporary = path.with_suffix(f".{os.getpid()}.tmp")
    try:
        temporary.write_bytes(b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", header)
                              + chunk(b"IDAT", zlib.compress(scanlines, 3)) + chunk(b"IEND", b""))
        temporary.replace(path)
    finally:
        temporary.unlink(missing_ok=True)


def map_paths(base):
    return base.with_name(base.name + "-field.png"), base.with_name(base.name + "-line.png")


def load_image(image):
    raw = subprocess.check_output([
        "magick", f"{image}[0]", "-resize", f"{FIELD_MAX}x{FIELD_MAX}>",
        "-colorspace", "sRGB", "-alpha", "on", "-depth", "8", "PAM:-"
    ], timeout=8, stderr=subprocess.PIPE)
    header, pixels = raw.split(b"ENDHDR\n", 1)
    info = dict(attribute.split() for attribute in header.splitlines()[1:] if not attribute.startswith(b"#"))
    width, height = int(info[b"WIDTH"]), int(info[b"HEIGHT"])
    if info[b"DEPTH"] != b"4" or len(pixels) != width * height * 4:
        raise ValueError("unexpected ImageMagick pixel format")
    return width, height, pixels


def distance_color(pixel, color):
    return sum((a - b) ** 2 for a, b in zip(pixel, color))


def flat_background(pixels, width, height):
    """Subtract a plain or gently graded backdrop using the colors at its edges."""
    alpha = pixels[3::4]
    if sum(value < 32 for value in alpha) > len(alpha) * .18:
        return bytearray(value > 127 for value in alpha), False

    channels = [pixels[channel::4] for channel in range(3)]
    rgb = list(zip(*channels))
    edge = min(width // 10, 8)
    mask = bytearray(width * height)
    if edge < 2 or height < 12:
        return None, False

    corners = [rgb[y * width + x] for x in (edge, width - edge)
               for y in (0, height // 3, height * 2 // 3, height - 1)]
    paper = all(min(pixel) > 195 and max(pixel) - min(pixel) < 18 for pixel in corners)
    disagreement = 0
    for y in range(height):
        start = width * y
        row = rgb[start:start + width]
        left, right = (tuple(sorted(channel)[edge // 2] for channel in zip(*side))
                       for side in (row[:edge], row[-edge:]))
        gradient = distance_color(left, right)
        if gradient > 64 ** 2:
            disagreement += 1
        if paper:
            # Bright vignettes curve away from the borders. Use the exposed
            # paper within each row and taper back to the edge observations.
            lightness = [(r + 2 * g + b) / 4 for r, g, b in row]
            bright = sorted(lightness)[int(width * .86)]
            for x, value in enumerate(lightness):
                edge_value = left[1] if x < width // 2 else right[1]
                blend = min(1, min(x, width - x - 1) / (width * .15))
                mask[start + x] = value + 20 < edge_value + (bright - edge_value) * blend
            continue
        threshold = 24 ** 2 + gradient * .07
        dr, dg, db = ((b - a) / (width - 1) for a, b in zip(left, right))
        for x, (r, g, b) in enumerate(row):
            r -= left[0] + dr * x
            g -= left[1] + dg * x
            b -= left[2] + db * x
            mask[start + x] = r * r + g * g + b * b > threshold
    if disagreement > height * .23:
        return None, False
    if paper:
        closed = subprocess.check_output([
            "magick", "-size", f"{width}x{height}", "-depth", "8", "gray:-",
            "-virtual-pixel", "edge", "-morphology", "Close", "Disk:2", "gray:-"
        ], input=bytes(value * 255 for value in mask), timeout=5)
        mask = bytearray(value > 127 for value in closed)
    return mask, paper


def detailed_foreground(pixels, width, height):
    raw = subprocess.check_output([
        "magick", "-size", f"{width}x{height}", "-depth", "8", "rgba:-",
        "-alpha", "off", "(", "+clone", "-blur", "0x3", ")",
        "-compose", "Difference", "-composite", "-channel", "RGB", "-separate",
        "+channel", "-evaluate-sequence", "max", "-threshold", "3%",
        "-virtual-pixel", "edge", "-morphology", "Close", "Disk:3", "gray:-",
    ], input=pixels, timeout=5)
    return bytearray(value > 127 for value in raw)


def patterned_background(pixels, width, height):
    raw = subprocess.check_output([
        "magick", "-size", f"{width}x{height}", "-depth", "8", "rgba:-",
        "-blur", "0x2", "rgb:-"
    ], input=pixels, timeout=5)
    mask = bytearray()
    for start in range(0, len(raw), width * 3):
        row = raw[start:start + width * 3]
        red, green, blue = (row[channel::3] for channel in range(3))
        r, g, b = (sorted(channel)[width // 2] for channel in (red, green, blue))
        mask.extend(255 if max(abs(x - r), abs(y - g), abs(z - b)) > 12 else 0
                    for x, y, z in zip(red, green, blue))
    cleaned = subprocess.check_output([
        "magick", "-size", f"{width}x{height}", "-depth", "8", "gray:-",
        "-morphology", "Open", "Disk:2", "-morphology", "Close", "Disk:2", "gray:-"
    ], input=mask, timeout=5)
    return bytearray(value > 127 for value in cleaned)


def tinted_background(pixels, width, height):
    border = list(range(width)) + list(range((height - 1) * width, height * width))
    for y in range(1, height - 1):
        border.extend((y * width, (y + 1) * width - 1))
    channels = [pixels[c::4] for c in range(3)]
    best = 0
    pair = None
    for a in range(3):
        for b in range(3):
            if a == b:
                continue
            differences = sorted(channels[a][i] - channels[b][i] for i in border)
            median = differences[len(border) // 2]
            if differences[len(border) // 10] >= 10 and median > best:
                best = median
                pair = (a, b)
    if pair is None:
        return None
    strong, weak = (channels[i] for i in pair)
    threshold = min(12, best // 4)
    mask = bytes(255 if a - b < threshold else 0 for a, b in zip(strong, weak))
    cleaned = subprocess.check_output([
        "magick", "-size", f"{width}x{height}", "-depth", "8", "gray:-",
        "-morphology", "Close", "Disk:3", "-morphology", "Open", "Disk:1", "gray:-"
    ], input=mask, timeout=5)
    return bytearray(value > 127 for value in cleaned)


def components(mask, width, height):
    """Split the mask into connected pixel groups."""
    remaining = mask.copy()
    for start, value in enumerate(remaining):
        if value == 0:
            continue
        group = [start]
        remaining[start] = 0
        for index in group:
            y, x = divmod(index, width)
            for neighbor in (index - 1 if x else index,
                             index + 1 if x + 1 < width else index,
                             index - width if y else index,
                             index + width if y + 1 < height else index):
                if remaining[neighbor]:
                    remaining[neighbor] = 0
                    group.append(neighbor)
        yield group


def subject_mask(mask, width, height, paper, allow_cropped=False, relaxed=False):
    if mask is None:
        return None
    area = width * height
    foreground = sum(mask)
    largest = []
    accepted = 0
    for group in components(mask, width, height):
        if relaxed:
            if len(group) > len(largest):
                largest = group
            continue
        if len(group) < area * .002:
            continue
        xs = [index % width for index in group]
        ys = [index // width for index in group]
        left, right = min(xs), max(xs)
        span_x = right - left + 1
        span_y = max(ys) - min(ys) + 1
        has_margin = left >= width * .02 and right < width * .98
        if allow_cropped:
            has_margin |= max(left, width - 1 - right) >= width * .10
        isolated = has_margin and len(group) >= foreground * .85
        if (.23 * height <= span_y and (span_x <= width * .74 or isolated or len(group) > area * .65)
                and len(group) >= span_x * span_y * .16):
            accepted += len(group)
            if len(group) > len(largest):
                largest = group
    if not largest or len(largest) == area:
        return None
    if not relaxed and (accepted < area * .015 or accepted < foreground * .70):
        return None

    cleaned = bytearray(area)
    for index in largest:
        cleaned[index] = 1
    # A black-and-white cutout can have exposed white details the same color
    # as its backdrop. Fill enclosed areas, including details cropped below.
    limit = .075 if paper else .002
    inverted = bytearray(value ^ 1 for value in cleaned)
    for hole in components(inverted, width, height):
        if len(hole) > area * limit:
            continue
        if all(width <= i and (paper or i < area - width) and 0 < i % width < width - 1 for i in hole):
            for index in hole:
                cleaned[index] = 1
    return cleaned


def contour_parameters(mask, width, height):
    """Trace both halves of each contour from its uppermost edge."""
    stride = width + 1
    edges = {}
    for index, inside in enumerate(mask):
        if not inside:
            continue
        y, x = divmod(index, width)
        point = y * stride + x
        sides = (
            (y == 0 or not mask[index - width], point, point + 1, y == 0),
            (x + 1 == width or not mask[index + 1], point + 1, point + stride + 1, x + 1 == width),
            (y + 1 == height or not mask[index + width], point + stride + 1, point + stride, y + 1 == height),
            (x == 0 or not mask[index - 1], point + stride, point, x == 0),
        )
        for active, first, last, offscreen in sides:
            if active:
                edges.setdefault(first, []).append((last, index, offscreen))

    parameters = {}
    while edges:
        start = point = next(iter(edges))
        contour = []
        points = []
        while point in edges:
            outgoing = edges[point]
            points.append(point)
            next_point, index, offscreen = outgoing.pop()
            if not outgoing:
                del edges[point]
            contour.append((index, offscreen))
            point = next_point
            if point == start:
                break
        length = len(contour)
        top = min(range(length), key=points.__getitem__)
        visible = length >= 4
        for step, (index, offscreen) in enumerate(contour):
            along = abs(step - top)
            parameter = max(1, min(along, length - along) * 510 // length)
            parameters[index] = parameter if visible and not offscreen else 0
    return parameters


def boundary_distance(contour, width, height):
    """Chamfer distance and the nearest contour parameter, propagated together."""
    stride = width + 2
    size = stride * (height + 2)
    distance = [100000] * size
    nearest = bytearray(size)
    for index, parameter in contour.items():
        y, x = divmod(index, width)
        target = (y + 1) * stride + x + 1
        distance[target] = 0
        nearest[target] = parameter

    for direction, rows, columns in ((1, range(1, height + 1), range(1, width + 1)),
                                     (-1, range(height, 0, -1), range(width, 0, -1))):
        for y in rows:
            for x in columns:
                i = y * stride + x
                if distance[i] == 0:
                    continue
                a = i - direction
                b = i - direction * stride
                c, d = b - 1, b + 1
                best = distance[i]
                source = i
                for previous, step in ((a, 10), (b, 10), (c, 14), (d, 14)):
                    candidate = distance[previous] + step
                    if candidate < best:
                        best, source = candidate, previous
                distance[i] = best
                nearest[i] = nearest[source]

    return ([distance[y * stride + x] / 10 for y in range(1, height + 1) for x in range(1, width + 1)],
            bytes(nearest[y * stride + x] for y in range(1, height + 1) for x in range(1, width + 1)))


def write_outline(field, line, mask, width, height, seed):
    contour = contour_parameters(mask, width, height)
    if not any(contour.values()):
        return False
    distance, pen = boundary_distance(contour, width, height)
    depths = sorted(d for d, inside in zip(distance, mask) if inside)
    inner_max = max(1, depths[int(.99 * (len(depths) - 1))])
    rgb = bytearray(len(mask) * 3)
    ink = bytearray(len(mask))
    for index, (d, inside, parameter) in enumerate(zip(distance, mask, pen)):
        signed = -(d + .5) if inside else max(.5, d - .5)
        offset = index * 3
        rgb[offset] = 0 if inside else min(255, int(signed * 255 / 48))
        rgb[offset + 1] = min(255, int(d * 255 / inner_max)) if inside else 0
        rgb[offset + 2] = min(255, max(0, round((signed + SD_RANGE) * 255 / (2 * SD_RANGE))))
        ink[index] = parameter if abs(signed) < SD_RANGE else 0
    png(field, width, height, rgb)

    rng = Random(seed)
    large = value_noise(rng, width, height, max(1, width / 9))
    small = value_noise(rng, width, height, max(1, width / 28))
    noise = (a * .6 + b * .4 for a, b in zip(large, small))
    warped = [d * (.75 + .5 * n) + n * .08 * max(width, height) for d, n in zip(distance, noise)]
    order = ranked(warped, [index for index, inside in enumerate(mask) if not inside])
    smoothed = blur(order, width, height, 4)
    rgb[0::3] = ink
    rgb[1::3] = smoothed[::2]
    rgb[2::3] = smoothed[1::2]
    png(line, width, height, rgb)
    return True


def prune_cache(lock):
    now = time.time()
    last_scan = os.fstat(lock.fileno())
    if last_scan.st_size and now - last_scan.st_mtime < 86400:
        return
    cutoff = now - 30 * 86400
    for path in CACHE.glob("outline-*"):
        if re.fullmatch(r"outline-[a-f0-9]{20}(?:-(?:line|field)\.png|\.none|\.lock)", path.name):
            if path.lstat().st_mtime < cutoff:
                path.unlink(missing_ok=True)
    lock.truncate(0)
    lock.write("1")
    lock.flush()


def outline(image):
    stat = image.stat()
    key = f"{MAP_VERSION}|{image}|{stat.st_size}|{stat.st_mtime_ns}"
    digest = hashlib.sha256(key.encode()).hexdigest()[:20]
    base = CACHE / f"outline-{digest}"
    field, line = map_paths(base)
    rejected = base.with_suffix(".none")
    with (CACHE / ".maps.lock").open("a+") as lock:
        fcntl.flock(lock, fcntl.LOCK_EX)
        if field.is_file() and line.is_file():
            field.touch()
            line.touch()
            prune_cache(lock)
            return field, line
        if rejected.is_file():
            rejected.touch()
            prune_cache(lock)
            return None
        prune_cache(lock)
        width, height, pixels = load_image(image)
        candidate, paper = flat_background(pixels, width, height)

        def render(mask):
            return mask is not None and write_outline(field, line, mask, width, height, int(digest, 16))

        if render(subject_mask(candidate, width, height, paper)):
            return field, line
        detail = detailed_foreground(pixels, width, height)
        detail_subject = subject_mask(detail, width, height, True, allow_cropped=True)
        if detail_subject is not None and sum(detail_subject) <= width * height * .65:
            if render(detail_subject):
                return field, line
            detail_subject = None

        pattern = patterned_background(pixels, width, height)
        pattern_subject = subject_mask(pattern, width, height, True)
        if pattern_subject is None or sum(pattern_subject) > width * height * .85:
            tint = tinted_background(pixels, width, height)
            if render(subject_mask(tint, width, height, True, allow_cropped=True)):
                return field, line
        if pattern_subject is not None and (detail_subject is None or sum(pattern_subject) < sum(detail_subject)):
            if render(pattern_subject):
                return field, line
        if render(detail_subject):
            return field, line
        for raw, fill_holes in ((detail, True), (candidate, paper), (pattern, True)):
            if render(subject_mask(raw, width, height, fill_holes, relaxed=True)):
                return field, line
        rejected.touch()
    return None


def main(image):
    CACHE.mkdir(parents=True, exist_ok=True)
    try:
        maps = outline(Path(image).resolve())
    except (OSError, ValueError, subprocess.SubprocessError) as error:
        print(f"wallfx: {error}", file=sys.stderr)
        maps = None
    print(json.dumps({"field": str(maps[0]), "line": str(maps[1])} if maps else None))


if __name__ == "__main__":
    if len(sys.argv) == 2:
        main(sys.argv[1])
    else:
        raise SystemExit(f"Usage: {sys.argv[0]} IMAGE")
