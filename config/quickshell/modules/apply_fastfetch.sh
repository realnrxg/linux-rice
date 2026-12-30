#!/bin/sh
set -eu

source_path=$1
config=$2

[ -f "$source_path" ] || exit 2

staging=$(mktemp -d -- "${config%/*}/.qs-fastfetch.XXXXXX")
trap 'rm -f -- "$staging/replacement"; rmdir -- "$staging"' EXIT
ln -s -- "$source_path" "$staging/replacement"

if [ ! -L "$config" ] && [ -e "$config" ]; then
    [ -f "$config" ] || exit 3
    backup=$(mktemp -- "$config.backup.XXXXXX")
    if ! cp -p -- "$config" "$backup"; then
        rm -f -- "$backup"
        exit 1
    fi
fi

mv -fT -- "$staging/replacement" "$config"
