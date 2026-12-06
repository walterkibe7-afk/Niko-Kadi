#!/bin/sh
printf '\033c\033]0;%s\a' Kadi
base_path="$(dirname "$(realpath "$0")")"
"$base_path/Kadi.x86_64" "$@"
