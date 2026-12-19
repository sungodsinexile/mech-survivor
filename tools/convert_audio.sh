#!/usr/bin/env bash
# Converts audio Godot can't import (aiff, flac, m4a, wma, opus) anywhere in the
# project to 16-bit wav next to the original, then moves the original into an
# _originals/ folder beside it (which Godot ignores). Safe to run again.
#   tools/convert_audio.sh
set -euo pipefail
cd "$(dirname "$0")/.."
find . \( -path ./.git -o -path ./.godot -o -name _originals \) -prune -o -type f \
  \( -iname '*.aif' -o -iname '*.aiff' -o -iname '*.flac' -o -iname '*.m4a' -o -iname '*.wma' -o -iname '*.opus' \) -print0 |
while IFS= read -r -d '' f; do
  out="${f%.*}.wav"
  echo "converting $f -> $out"
  ffmpeg -nostdin -loglevel error -y -i "$f" -c:a pcm_s16le "$out"
  dir="$(dirname "$f")/_originals"
  mkdir -p "$dir"; touch "$dir/.gdignore"
  mv "$f" "$dir/"
done
# .wav files Godot can't import either: not plain PCM (ADPCM, mp3-in-wav…), or
# PCM in the "extensible" header ffmpeg writes for 24-bit/multichannel. Re-encode
# them in place as plain 16-bit PCM, keeping the original in _originals/.
find . \( -path ./.git -o -path ./.godot -o -name _originals \) -prune -o -type f -iname '*.wav' -print0 |
while IFS= read -r -d '' f; do
  codec="$(ffprobe -v error -select_streams a:0 -show_entries stream=codec_name -of csv=p=0 "$f" || true)"
  tag="$(od -An -tx2 -j20 -N2 "$f" | tr -d ' ')"
  case "$codec" in
    pcm_s16le|pcm_s24le|pcm_s32le|pcm_f32le|pcm_u8) ok=1 ;;
    *) ok=0 ;;
  esac
  if [ "$tag" = "fffe" ]; then ok=0; fi
  if [ "$ok" = 0 ]; then
    echo "re-encoding $f ($codec, format tag $tag) as plain 16-bit PCM"
    dir="$(dirname "$f")/_originals"
    mkdir -p "$dir"; touch "$dir/.gdignore"
    mv "$f" "$dir/"
    ffmpeg -nostdin -loglevel error -y -i "$dir/$(basename "$f")" -c:a pcm_s16le "$f"
  fi
done
