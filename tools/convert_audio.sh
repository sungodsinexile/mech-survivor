#!/usr/bin/env bash
# Converts audio Godot can't import (aiff, flac, m4a, wma, opus) anywhere in the
# project to 16-bit wav next to the original, then moves the original to
# audio/_originals/ (which Godot ignores). Safe to run again.
#   tools/convert_audio.sh
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p audio/_originals
touch audio/_originals/.gdignore
find . \( -path ./.git -o -path ./.godot -o -path ./audio/_originals \) -prune -o -type f \
  \( -iname '*.aif' -o -iname '*.aiff' -o -iname '*.flac' -o -iname '*.m4a' -o -iname '*.wma' -o -iname '*.opus' \) -print0 |
while IFS= read -r -d '' f; do
  out="${f%.*}.wav"
  echo "converting $f -> $out"
  ffmpeg -nostdin -loglevel error -y -i "$f" -c:a pcm_s16le "$out"
  mv "$f" audio/_originals/
done
