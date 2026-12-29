#!/usr/bin/env bash
# Generates a test video (colour bars, a clock and a tone) with the ffmpeg of the backend image.
# Usage: scripts/make-video.sh <output.mp4> [seconds]
set -euo pipefail
source "$(dirname "$0")/lib.sh"
need docker
output="$1"
seconds="${2:-20}"
image="$(kubectl kustomize "$ROOT/manifests/base" | awk '$1 == "image:" && $2 ~ /ginflix-backend/ {print $2; exit}')"

docker run --rm --entrypoint ffmpeg "$image" -hide_banner -loglevel error \
  -f lavfi -i "testsrc2=size=1280x720:rate=25:duration=$seconds" \
  -f lavfi -i "sine=frequency=440:duration=$seconds" \
  -c:v libx264 -preset veryfast -pix_fmt yuv420p -c:a aac -shortest \
  -movflags frag_keyframe+empty_moov -f mp4 - > "$output"
