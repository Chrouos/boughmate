#!/bin/bash
# to-jpeg.sh <filmed folder> <output folder>: the pictures as JPEG, which the player decodes faster.
set -euo pipefail
for dir in "$1"/*/*/; do
    to="$2/$(basename "$(dirname "$dir")")/$(basename "$dir")"; mkdir -p "$to"; echo "$dir" "$to"
done | xargs -P 6 -L1 sh -c 'ffmpeg -y -v error -i "$0/%04d.png" -q:v 1 -qmin 1 -pix_fmt yuvj444p -start_number 0 "$1/%04d.jpg"'
