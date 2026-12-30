#!/usr/bin/env bash
# Uploads two generated videos through the admin page and plays one, in a headless Chromium.
# Downloads a browser image of about 1 GB the first time. Screenshots go to screenshots/.
set -euo pipefail
source "$(dirname "$0")/lib.sh"
source "$ROOT/scripts/tools.sh"
need curl docker kind kubectl python3
require_cluster

DRIVER_PORT="${DRIVER_PORT:-14444}"
OUTPUT="$ROOT/screenshots"
work="$(mktemp -d)"
container="ginflix-browser"
trap 'docker rm --force "$container" >/dev/null 2>&1; rm -rf "$work"' EXIT

step "Generating two videos"
listed="$(curl --silent --fail "$BASE_URL/api/videos")"
file_for() { # <title>: a free name, because a pod refuses a file name that it has already converted
  if grep -qF "$1.mp4" <<<"$listed"; then echo "$work/$1 $(date +%H%M%S).mp4"; else echo "$work/$1.mp4"; fi
}
gradients="$(file_for "Slow gradients")"
mandelbrot="$(file_for "Mandelbrot zoom")"
"$ROOT/scripts/make-video.sh" "$gradients" 16 \
  "gradients=size=1280x720:rate=25:c0=0x1b2a6b:c1=0xd9527a:c2=0xf2a65a:nb_colors=3:speed=0.02:seed=7"
"$ROOT/scripts/make-video.sh" "$mandelbrot" 16 \
  "mandelbrot=size=1280x720:rate=25:start_scale=0.6:end_scale=0.002:end_pts=400"

step "Using the two interfaces in Chromium"
start_chromium "$container" "$DRIVER_PORT"
curl --silent --retry 30 --retry-delay 1 --retry-all-errors --fail --output /dev/null "http://127.0.0.1:$DRIVER_PORT/status"
python3 "$ROOT/tests/browser_test.py" "http://127.0.0.1:$DRIVER_PORT" "$BASE_URL" "$OUTPUT" "$gradients" "$mandelbrot"
step "Browser test passed, screenshots in $OUTPUT"
