import fcntl
import hashlib
import json
import math
import os
from pathlib import Path
import re
import select
import subprocess
import sys
import time


CONFIRM_SECONDS = 12
OUTPUT_NAME = re.compile(r"[A-Za-z0-9_.:-]+")
DISPLAY_MODE = re.compile(r"[0-9]+x[0-9]+@[0-9]+(?:\.[0-9]+)?")


def read_monitor(output):
    reply = subprocess.run(
        ["hyprctl", "-j", "monitors"], stdin=subprocess.DEVNULL, capture_output=True,
        check=True, timeout=5,
    )
    monitors = json.loads(reply.stdout)
    if not isinstance(monitors, list):
        raise ValueError("Hyprland returned an invalid monitor list")
    for monitor in monitors:
        if isinstance(monitor, dict) and monitor.get("name") == output:
            return monitor
    raise ValueError(f"Hyprland no longer reports display {output}")


def monitor_rule(monitor, mode, scale):
    output = monitor["name"]
    x, y, transform = monitor["x"], monitor["y"], monitor.get("transform", 0)
    if (not OUTPUT_NAME.fullmatch(output) or not DISPLAY_MODE.fullmatch(mode)
            or not math.isfinite(scale) or scale <= 0
            or any(type(value) is not int for value in (x, y, transform))):
        raise ValueError("Hyprland reported an invalid display setting")

    rule = (f'hl.monitor({{ output = "{output}", mode = "{mode}", '
            f'position = "{x}x{y}", scale = {scale}, transform = {transform}')
    mirror = monitor.get("mirrorOf")
    if isinstance(mirror, str) and mirror != "none" and OUTPUT_NAME.fullmatch(mirror):
        rule += f', mirror = "{mirror}"'
    if "2101010" in str(monitor.get("currentFormat", "")):
        rule += ", bitdepth = 10"
    return rule + " })"


def apply(rule):
    try:
        reply = subprocess.run(
            ["hyprctl", "eval", rule], stdin=subprocess.DEVNULL,
            capture_output=True, timeout=5,
        )
    except (OSError, subprocess.TimeoutExpired):
        return False
    return reply.returncode == 0 and reply.stdout.strip().lower() == b"ok"


def trial(output, mode, scale):
    runtime = Path(os.environ["XDG_RUNTIME_DIR"])
    instance = hashlib.sha256(os.environ["HYPRLAND_INSTANCE_SIGNATURE"].encode()).hexdigest()
    with (runtime / f"quickshell-display-{instance}.lock").open("a") as lock:
        try:
            fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
        except BlockingIOError:
            return 3

        monitor = read_monitor(output)
        current_mode = f'{monitor["width"]}x{monitor["height"]}@{monitor["refreshRate"]:.2f}'
        current_scale = float(monitor["scale"])
        previous = monitor_rule(monitor, current_mode, current_scale)
        requested = monitor_rule(monitor, mode or current_mode, float(scale) if scale else current_scale)
        if not apply(requested):
            return 1 if apply(previous) else 2

        deadline = time.monotonic() + CONFIRM_SECONDS
        try:
            os.write(1, b"applied\n")
            ready, _, _ = select.select([0], [], [], max(0, deadline - time.monotonic()))
            if ready and os.read(0, 1) == b"K" and time.monotonic() < deadline:
                return 0
        except OSError:
            pass

        return 0 if apply(previous) else 2


def main(output, mode, scale):
    worker = os.fork()
    if worker:
        _, status = os.waitpid(worker, 0)
        return os.waitstatus_to_exitcode(status)

    os.setsid()
    try:
        result = trial(output, mode, scale)
    except (OSError, KeyError, ValueError, TypeError, subprocess.SubprocessError) as error:
        print(error, file=sys.stderr)
        result = 4
    os._exit(result)


if __name__ == "__main__":
    sys.exit(main(*sys.argv[1:]))
