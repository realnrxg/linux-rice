#!/bin/sh
set -eu

source_path=$1
save_dir=$2
timestamp=$3

[ -f "$source_path" ] || exit 1
umask 077
mkdir -p -- "$save_dir"
staging=$(mktemp -d -- "$save_dir/.qs-screenshot.XXXXXX")
trap 'rm -f -- "$staging/image"; rmdir -- "$staging"' EXIT
cp -- "$source_path" "$staging/image"
destination="$save_dir/Screenshot_${timestamp}_${staging##*.}.png"
ln -- "$staging/image" "$destination"
printf '%s\n' "$destination"
