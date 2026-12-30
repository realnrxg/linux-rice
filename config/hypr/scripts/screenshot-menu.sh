#!/usr/bin/env bash
# Super + Shift + S: freeze the desktop while selecting a region.
set -u

capture=""
umask 077

# Prevent a second shortcut press from stacking another freeze overlay.
exec 9>"${XDG_RUNTIME_DIR:?}/hypr-screenshot.lock" || exit 1
flock -n 9 || exit 0

"$(dirname -- "${BASH_SOURCE[0]}")/hyprpicker" -r -z -q 9>&- &
picker_pid=$!
stop_picker() {
    kill "$picker_pid" 2>/dev/null || true
    wait "$picker_pid" 2>/dev/null || true
}
cleanup() {
    if [[ -n "$picker_pid" ]]; then stop_picker; fi
    if [[ -n "$capture" ]]; then rm -f -- "$capture"; fi
}
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

# Give the freeze overlay time to map before slurp draws above it.
sleep 0.25
kill -0 "$picker_pid" 2>/dev/null || exit 1

GEO="$(slurp)" || exit 0
[ -n "${GEO}" ] || exit 0

capture=$(mktemp --suffix=.png -- "$XDG_RUNTIME_DIR/qs-capture-XXXXXXXXXX") || exit 1
grim -g "$GEO" "$capture" || exit 1
stop_picker
picker_pid=""
wl-copy --type image/png 9>&- < "$capture" || exit 1
qs ipc call dynamic-island showPrivateCapture "${capture##*/}" || exit 1
capture=""
