#!/usr/bin/env bash
# End-to-end checks through the Ingress: pages, upload, conversion, playlists, segments.
#
# The streamer answers 200 with an empty body when an object is missing, so a status code
# proves nothing: every object is checked by its content.
set -euo pipefail
source "$(dirname "$0")/lib.sh"

CONVERSION_TIMEOUT="${CONVERSION_TIMEOUT:-300}"
WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT

ok()   { printf '    ok   %s\n' "$*"; }
fail() { printf '    FAIL %s\n' "$*" >&2; exit 1; }
get()  { curl --silent --show-error --fail --max-time 60 "$@"; }

download() { # <object key> <file name>: fetches an object through the streamer
  get --get --data-urlencode "file=$1" --output "$WORK/$2" "$BASE_URL/stream"
}
first_bytes() { od -An -N "$2" -tx1 "$WORK/$1" | tr -d ' \n'; } # <file name> <count>
status_field() { jq -r ".$1" "$WORK/status.json"; }

check_page() { # <path> <expected title>
  get --retry 10 --retry-delay 2 --retry-all-errors "$BASE_URL$1" > "$WORK/page.html"
  grep -q "<title>$2</title>" "$WORK/page.html" || fail "'$2' is not served on $1"
  ok "'$2' page on $1"
}

upload_video() { # sets VIDEO_ID
  # A new name each time: the backend refuses to convert the same file name twice in a pod.
  local title
  title="ginflix-demo-$(date +%Y%m%d-%H%M%S).mp4"
  "$ROOT/scripts/make-video.sh" "$WORK/$title"
  VIDEO_ID="$(get --form "file=@$WORK/$title;type=video/mp4" "$BASE_URL/api/video" | jq -er .id)" || fail "upload refused"
  ok "uploaded $title ($(wc -c < "$WORK/$title") bytes)"
}

wait_for_conversion() { # leaves the final status in status.json
  local start=$SECONDS
  while true; do
    get "$BASE_URL/api/video/status?id=$VIDEO_ID" > "$WORK/status.json"
    case "$(status_field status)" in
      completed) break ;;
      error)     fail "conversion failed: $(status_field error)" ;;
    esac
    (( SECONDS - start < CONVERSION_TIMEOUT )) || fail "still '$(status_field status)' after ${CONVERSION_TIMEOUT}s"
    sleep 2
  done
  ok "converted in $((SECONDS - start))s"
  get "$BASE_URL/api/videos" | jq -e --arg id "$VIDEO_ID" 'any(.[]; .id == $id)' >/dev/null || fail "the video is not listed"
  ok "listed by /api/videos"
}

check_variant() { # <key of the variant playlist>
  local segment size
  download "$1" variant.m3u8
  segment="$(grep -m 1 '\.ts$' "$WORK/variant.m3u8")" || fail "no segment in ${1##*/}"
  download "${segment#*file=}" segment.ts
  # MPEG-TS is made of 188-byte packets starting with 0x47.
  size="$(wc -c < "$WORK/segment.ts")"
  [[ "$size" -gt 0 && $((size % 188)) -eq 0 && "$(first_bytes segment.ts 1)" == 47 ]] ||
    fail "${segment##*/} is not an MPEG-TS segment ($size bytes)"
  ok "${1##*/}: first segment is MPEG-TS, $size bytes"
}

check_playback() { # master playlist, then variants, then segments, as a player does
  local variant variants
  download "$(status_field hls_url)" master.m3u8
  [[ "$(head -n 1 "$WORK/master.m3u8")" == "#EXTM3U" ]] || fail "master.m3u8 does not start with #EXTM3U"
  ok "master.m3u8 starts with #EXTM3U"
  mapfile -t variants < <(sed -n 's/^\/stream?file=//p' "$WORK/master.m3u8")
  [[ ${#variants[@]} -eq 3 ]] || fail "expected 3 variants, found ${#variants[@]}"
  for variant in "${variants[@]}"; do check_variant "$variant"; done
  download "$(status_field thumbnail_url)" thumbnail.jpg
  [[ "$(first_bytes thumbnail.jpg 2)" == ffd8 ]] || fail "the thumbnail is not a JPEG"
  ok "thumbnail is a JPEG"
}

need curl jq docker kubectl
require_cluster
step "Checking $BASE_URL"
check_page / "Ginflix"
check_page /admin/ "Video Uploader"
upload_video
wait_for_conversion
check_playback
step "Smoke test passed"
