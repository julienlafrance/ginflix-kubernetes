#!/usr/bin/env bash
# Generates a test video (by default colour bars and a clock, with a tone) with the ffmpeg of a
# backend pod, so that this machine needs neither ffmpeg nor a copy of the image.
# Usage: scripts/make-video.sh <output.mp4> [seconds] [ffmpeg video source]
set -euo pipefail
source "$(dirname "$0")/lib.sh"
need kubectl
require_cluster
output="$1"
seconds="${2:-20}"
source_filter="${3:-testsrc2=size=1280x720:rate=25}"

kn exec deployment/ginflix-backend -- ffmpeg -hide_banner -loglevel error \
  -f lavfi -i "$source_filter" \
  -f lavfi -i "sine=frequency=440:duration=$seconds" -t "$seconds" \
  -c:v libx264 -preset veryfast -pix_fmt yuv420p -c:a aac \
  -movflags frag_keyframe+empty_moov -f mp4 - > "$output"
