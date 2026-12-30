import os
from pathlib import Path
import subprocess
import sys
import tempfile
import tomllib


def main(args):
    config = Path(os.environ.get("XDG_CONFIG_HOME") or Path.home() / ".config") / "matugen/config.toml"
    if config.is_file():
        source = config.read_text()
        wallpaper = tomllib.loads(source).get("config", {}).get("wallpaper", {})
        if wallpaper.get("set"):
            import tomlkit

            settings = tomlkit.parse(source)
            settings["config"]["wallpaper"]["set"] = False
            with tempfile.NamedTemporaryFile(mode="w", dir=config.parent, suffix=".toml") as override:
                override.write(tomlkit.dumps(settings))
                override.flush()
                return subprocess.run(["matugen", *args, "--config", override.name]).returncode

    return subprocess.run(["matugen", *args]).returncode


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
