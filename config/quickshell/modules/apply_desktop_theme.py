import fcntl
import json
import os
from pathlib import Path
import re
import shutil
import subprocess
import sys
import tempfile


def run(*args, **kwargs):
    return subprocess.run(args, check=True, text=True, **kwargs)


def render_colors(palette, mode):
    roles = {
        "background": "background surface_dim surface_container_lowest",
        "panel": "surface surface_container surface_container_low",
        "raised": "surface_bright surface_variant surface_container_high surface_container_highest primary_container secondary_container",
        "text": "on_background on_surface on_primary_container",
        "secondary": "on_surface_variant secondary on_secondary_container",
        "border": "outline_variant",
        "accent": "source_color primary primary_fixed primary_fixed_dim surface_tint outline",
        "onAccent": "on_primary on_primary_fixed on_primary_fixed_variant",
    }
    colors = {role: {key: {"color": palette[field]} for key in ("default", mode)}
              for field, names in roles.items() for role in names.split()}
    return json.dumps({"colors": colors})


def write_config(path, text):
    path = path.resolve()
    path.parent.mkdir(parents=True, exist_ok=True)
    if path.exists() and path.read_text() == text:
        return
    with tempfile.NamedTemporaryFile("w", dir=path.parent, delete=False) as out:
        out.write(text)
    staged = Path(out.name)
    try:
        if path.exists():
            shutil.copymode(path, staged)
        staged.replace(path)
    finally:
        staged.unlink(missing_ok=True)


def configure_gtk(config, palette, dark):
    names = {
        "background": "theme_bg_color theme_base_color window_bg_color view_bg_color",
        "text": "theme_text_color theme_fg_color window_fg_color view_fg_color",
        "panel": "headerbar_bg_color popover_bg_color card_bg_color sidebar_bg_color",
        "accent": "theme_selected_bg_color accent_bg_color accent_color",
        "onAccent": "theme_selected_fg_color accent_fg_color",
    }
    css = "".join(f"@define-color {name} {palette[field]};\n"
                  for field, aliases in names.items() for name in aliases.split())
    for version in ("gtk-3.0", "gtk-4.0"):
        folder = config / version
        modern = ""
        if version == "gtk-4.0":
            variables = [name for group in names.values() for name in group.split() if not name.startswith("theme_")]
            modern = ":root {\n" + "".join(f"  --{n.replace('_', '-')}: @{n};\n" for n in variables) + "}\n"
        write_config(folder / "qs-desktop-colors.css", css + modern)
        stylesheet = folder / "gtk.css"
        existing = stylesheet.read_text() if stylesheet.exists() else ""
        include = '@import url("qs-desktop-colors.css");'
        if include not in existing:
            write_config(stylesheet, include + "\n" + existing)
        settings = folder / "settings.ini"
        if settings.exists():
            existing = settings.read_text()
            write_config(settings, re.sub(r"(?m)^(gtk-application-prefer-dark-theme\s*=)[^\n]*",
                                          lambda m: m[1] + str(int(dark)), existing))


def apply(palette, instance="", motion="animate"):
    preset = palette["id"]
    if not re.fullmatch(r"[a-z0-9-]+", preset):
        raise ValueError("Invalid preset")
    wall = Path(__file__).resolve().parents[1] / "wallpapers" / (preset + ".png")
    if not wall.is_file():
        raise ValueError("Wallpaper missing for this preset")
    for tool in ("awww", "matugen", "gsettings"):
        if not shutil.which(tool):
            raise ValueError(f"Install {tool} to apply desktop themes")

    config = Path(os.environ.get("XDG_CONFIG_HOME") or Path.home() / ".config")
    link = config / "hypr/current_wallpaper"
    if link.exists() and not link.is_symlink():
        raise ValueError("current_wallpaper is a regular file; move it before switching")
    mode = "light" if preset == "classic-light" else "dark"
    run("awww", "query", stdout=subprocess.DEVNULL)
    key = ("org.gnome.desktop.interface", "color-scheme")
    desired = "prefer-" + mode
    previous = run("gsettings", "get", *key, capture_output=True).stdout.strip()
    if previous != repr(desired):
        if run("gsettings", "writable", *key, capture_output=True).stdout.strip() != "true":
            raise ValueError("The system color scheme is read-only")
        run("gsettings", "set", *key, desired)
    stage = "system color scheme"
    try:
        if previous != repr(desired):
            current = run("gsettings", "get", *key, capture_output=True).stdout.strip()
            if current == previous:
                print("The system did not save the color scheme")
                sys.exit(1)
            if current != repr(desired):
                raise ValueError("Unexpected system color scheme")
        stage = "Matugen templates"
        run(sys.executable, "-I", str(Path(__file__).with_name("matugen_colors.py")),
            "image", str(wall), "--mode", mode, "--source-color-index", "0",
            "--import-json-string", render_colors(palette, mode), stdout=sys.stderr)
        stage = "wallpaper"
        outputs = run("awww", "query", capture_output=True).stdout.splitlines()
        if not outputs or not all(line.rstrip().endswith(str(wall)) for line in outputs):
            run(sys.executable, "-I", str(Path(__file__).parent / "wallfx/switch.py"),
                str(wall), instance, motion, stdout=sys.stderr)
        link.parent.mkdir(parents=True, exist_ok=True)
        with tempfile.TemporaryDirectory(dir=link.parent) as temporary:
            staged = Path(temporary) / "wallpaper"
            staged.symlink_to(wall)
            staged.replace(link)
        stage = "GTK colors"
        configure_gtk(config, palette, mode == "dark")
        if (os.environ.get("HYPRLAND_INSTANCE_SIGNATURE") and shutil.which("hyprctl")
                and os.environ.get("GTK_THEME") in ("Adwaita", "Adwaita:dark")):
            stage = "Hyprland environment"
            variant = "Adwaita:dark" if mode == "dark" else "Adwaita"
            prefer_dark = int(mode == "dark")
            run("hyprctl", "eval", f'hl.env("GTK_THEME", "{variant}"); hl.env("GTK_APPLICATION_PREFER_DARK_THEME", "{prefer_dark}")',
                stdout=sys.stderr)
    except (OSError, ValueError, subprocess.CalledProcessError) as error:
        print(f"Preset incomplete at {stage}. Some desktop settings may have changed.")
        print(error, file=sys.stderr)
        sys.exit(2)



if __name__ == "__main__":
    try:
        with (Path(os.environ["XDG_RUNTIME_DIR"]) / "qs-desktop-theme.lock").open("a") as lock:
            fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
            apply(json.loads(sys.argv[1]), *sys.argv[2:4])
    except BlockingIOError:
        print("Another theme is being applied")
        sys.exit(1)
    except subprocess.CalledProcessError as error:
        print(f"{error.cmd[0]} failed to apply this preset")
        sys.exit(1)
    except (KeyError, OSError, ValueError) as error:
        print(str(error))
        sys.exit(1)
