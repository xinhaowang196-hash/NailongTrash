#!/bin/bash
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd)"
work="$root/.build"
mkdir -p "$root/dist"
"$work/render" "$root/Assets" preview | "${FFMPEG:-ffmpeg}" -loglevel error \
    -f rawvideo -pix_fmt rgba -s 960x960 -r 60 -i - -i "$root/Assets/Laugh.wav" \
    -map 0:v -map 1:a -vf 'scale=out_color_matrix=bt709:out_range=tv,format=yuv420p' \
    -color_primaries bt709 -color_trc bt709 -colorspace bt709 \
    -c:v libx264 -preset fast -crf 16 -c:a aac -b:a 192k -movflags faststart \
    -y "$root/dist/奶龙废纸篓-效果预览.mp4"
