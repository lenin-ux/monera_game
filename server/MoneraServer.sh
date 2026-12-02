#!/bin/sh
printf '\033c\033]0;%s\a' Monera.run
base_path="$(dirname "$(realpath "$0")")"
"$base_path/MoneraServer.arm64" "$@"
