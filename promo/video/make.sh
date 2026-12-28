#!/bin/bash
# make.sh <clips folder> <intro|promo> <zh|en> <wide|tall> <output folder>: one finished video.
set -euo pipefail
mkdir -p "$5"
clips=$(cd "$1" && pwd) out=$(cd "$5" && pwd)
cd "$(dirname "$0")"
work=$(mktemp -d); trap 'rm -rf "$work"' EXIT
node render.mjs "$clips" "$2" "$3" "$4" "$work/shots" ""
python3 music.py "$work/shots/events.json" "$work/music.wav"
node render.mjs "$clips" "$2" "$3" "$4" "$work/silent.mp4" 60
ffmpeg -y -v error -i "$work/silent.mp4" -i "$work/music.wav" -c:v copy -af loudnorm=I=-15:TP=-1.5:LRA=9 -ar 48000 -c:a aac -b:a 256k \
    -shortest -movflags +faststart "$out/boughmate-$2-$3-$4.mp4"
