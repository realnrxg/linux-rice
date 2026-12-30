#!/usr/bin/env bash
set -u

capture=""
umask 077

exec 9>"${XDG_RUNTIME_DIR:?}/hypr-screenshot.lock" || exit 1
flock -n 9 || exit 0

picker_pid=""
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

picker=$(command -v hyprpicker) || picker="${XDG_CONFIG_HOME:-$HOME/.config}/hypr/scripts/hyprpicker"
if [[ -x "$picker" ]]; then
    "$picker" -r -z -q 9>&- &
    picker_pid=$!
    sleep 0.25
    kill -0 "$picker_pid" 2>/dev/null || picker_pid=""
fi

GEO="$(slurp)" || exit 0
[ -n "${GEO}" ] || exit 0

capture=$(mktemp --suffix=.png -- "$XDG_RUNTIME_DIR/qs-capture-XXXXXXXXXX") || exit 1
grim -g "$GEO" "$capture" || exit 1
if [[ -n "$picker_pid" ]]; then stop_picker; fi
picker_pid=""
wl-copy --type image/png 9>&- < "$capture" || exit 1
qs ipc -i "$1" call dynamic-island showPrivateCapture "${capture##*/}" || exit 1
capture=""
