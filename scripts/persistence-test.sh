#!/usr/bin/env bash
# Deletes the MongoDB pod, then the storage pod, and checks that the videos are still there.
set -euo pipefail
source "$(dirname "$0")/lib.sh"
need curl jq kubectl
require_cluster

list() { curl --silent --show-error --fail --max-time 40 "$BASE_URL/api/videos" | jq -c 'map({id, hls_url}) | sort'; }
playlists() { # one checksum for the master playlists of all the videos in $1
  local url
  jq -r '.[].hls_url' <<<"$1" | while read -r url; do
    curl --silent --fail --get --data-urlencode "file=$url" "$BASE_URL/stream" > "$work/playlist"
    [[ -s "$work/playlist" ]] || die "$url is empty"
    cat "$work/playlist"
  done | sha256sum
}
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT

before="$(list)"
[[ "$before" != "[]" ]] || die "no video to look for: run 'make smoke-test' first"
playlists_before="$(playlists "$before")"

for pod in mongo-0 garage-0; do
  step "Deleting $pod"
  uid="$(kn get pod "$pod" -o jsonpath='{.metadata.uid}')"
  kn delete pod "$pod" >/dev/null
  kn rollout status "statefulset/${pod%-0}" --timeout=180s
  [[ "$(kn get pod "$pod" -o jsonpath='{.metadata.uid}')" != "$uid" ]] || die "$pod was not replaced"
done
kn wait --for=condition=available deployment/ginflix-backend --timeout=120s >/dev/null

[[ "$(list)" == "$before" ]] || die "the list of videos changed"
[[ "$(playlists "$before")" == "$playlists_before" ]] || die "a playlist changed"
step "Persistence test passed: $(jq length <<<"$before") video(s) found again, same playlists"
