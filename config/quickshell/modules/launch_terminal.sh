#!/bin/sh

launch_with() {
    terminal=$1
    shift
    case ${terminal##*/} in
        kitty|gnome-terminal) exec "$terminal" -- "$@" ;;
        wezterm) exec "$terminal" start -- "$@" ;;
        xfce4-terminal) exec "$terminal" -x "$@" ;;
        *) exec "$terminal" -e "$@" ;;
    esac
}

if [ -n "${TERMINAL:-}" ] && command -v "$TERMINAL" >/dev/null 2>&1; then
    launch_with "$TERMINAL" "$@"
fi

if command -v xdg-terminal-exec >/dev/null 2>&1; then
    exec xdg-terminal-exec -- "$@"
fi

if [ -n "${WAYLAND_DISPLAY:-}" ] && command -v foot >/dev/null 2>&1; then
    launch_with foot "$@"
fi

for terminal in x-terminal-emulator alacritty kitty wezterm ghostty konsole gnome-terminal xfce4-terminal xterm; do
    if command -v "$terminal" >/dev/null 2>&1; then
        launch_with "$terminal" "$@"
    fi
done

printf '%s\n' "Quickshell could not find a terminal emulator." >&2
exit 127
