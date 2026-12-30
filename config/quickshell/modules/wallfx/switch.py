import fcntl
import json
import os
from pathlib import Path
import subprocess
import sys
import time
import uuid


def previous_images():
    output = subprocess.check_output(["awww", "query", "--json"], text=True, timeout=3)
    images = {}
    for monitor in json.loads(output)[""]:
        displaying = monitor.get("displaying")
        image = displaying.get("image") if isinstance(displaying, dict) else None
        if not image or not Path(image).is_file():
            return {}
        images[monitor["name"]] = Path(image).resolve().as_uri()
    return images


def wallpaper(image, instance, animate):
    def ipc(action, *args):
        return subprocess.check_output(
            ["qs", "ipc", "-i", instance, "call", "wallpaperTransition", action, *args],
            text=True, timeout=2,
        ).strip()

    def finish(result):
        try:
            ipc("finish", token, result)
        except (OSError, subprocess.SubprocessError):
            pass

    image = Path(image).resolve(strict=True)
    token = uuid.uuid4().hex
    prepared = covered = False
    try:
        old = previous_images() if instance and animate else {}
        if old and any(uri != image.as_uri() for uri in old.values()):
            maps = json.loads(subprocess.check_output(
                [sys.executable, "-I", str(Path(__file__).with_name("maps.py")), str(image)],
                text=True, timeout=15,
            ))
            if maps:
                scene = dict(token=token, old=old, image=image.as_uri(), 
                             field=Path(maps["field"]).as_uri(),
                             line=Path(maps["line"]).as_uri())
                prepared = ipc("prepare", json.dumps(scene)) == token
                deadline = time.monotonic() + 3
                while prepared and time.monotonic() < deadline:
                    state = ipc("state", token)
                    if state == "covered":
                        covered = True
                        break
                    if state != "loading":
                        break
                    time.sleep(0.06)
    except (OSError, ValueError, KeyError, subprocess.SubprocessError) as error:
        print(f"Wallpaper transition unavailable: {error}", file=sys.stderr)

    if prepared and not covered:
        finish("cancel")
    try:
        transition = "grow" if animate and not covered else "none"
        subprocess.run(["awww", "img", str(image), "--transition-type", transition], check=True)
    except BaseException:
        if covered:
            finish("cancel")
        raise
    if covered:
        finish("applied")


if __name__ == "__main__":
    with (Path(os.environ["XDG_RUNTIME_DIR"]) / "quickshell-wallpaper-transition.lock").open("a") as lock:
        fcntl.flock(lock, fcntl.LOCK_EX)
        wallpaper(sys.argv[1], sys.argv[2], sys.argv[3] == "animate")
