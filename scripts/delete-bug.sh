#!/usr/bin/env bash
# Shows why the Ingress blocks deletions: deletes ONE video by calling the backend Service
# directly, and counts the objects of the bucket before and after.
# This erases the files of every video of the demonstration.
set -euo pipefail
source "$(dirname "$0")/lib.sh"
need curl jq kubectl kind
require_cluster

LOCAL_PORT="${LOCAL_PORT:-18080}"
BACKEND="http://127.0.0.1:$LOCAL_PORT"

endpoint="$(kn exec deployment/ginflix-backend -- printenv GARAGE_ENDPOINT)"
[[ "$endpoint" == garage:3900 ]] || die "the backend uses $endpoint: this script only touches the in-cluster storage"

kubectl --context "kind-$CLUSTER" -n "$NAMESPACE" port-forward service/ginflix-backend "$LOCAL_PORT:8080" >/dev/null &
trap 'kill %1' EXIT
curl --silent --retry 10 --retry-delay 1 --retry-all-errors --output /dev/null "$BACKEND/api/videos"

readable_videos() { # videos whose master playlist is not empty
  local url count=0
  while read -r url; do
    [[ "$(curl --silent --get --data-urlencode "file=$url" "$BASE_URL/stream" | wc -c)" -eq 0 ]] || count=$((count + 1))
  done < <(curl --silent --fail "$BACKEND/api/videos" | jq -r '.[].hls_url')
  echo "$count"
}
report() {
  info "$1: $(bucket_objects) objects, $(curl --silent --fail "$BACKEND/api/videos" | jq length) video(s) listed," \
    "$(readable_videos) readable"
}

videos="$(curl --silent --fail "$BACKEND/api/videos")"
[[ "$(jq length <<<"$videos")" -ge 2 ]] || die "two videos are needed: run 'make smoke-test' again"

step "Deleting one video, directly on the backend Service"
report "before"
curl --silent --show-error --fail --request DELETE "$BACKEND/api/video/delete?id=$(jq -r '.[0].id' <<<"$videos")"
printf '\n'
report "after"
step "What the backend logged"
kn logs --selector app=ginflix-backend --since=15s --tail=-1 | sed 's/\x1b\[[0-9;]*m//g; s/^/    /' |
  grep 'function=deleteFromS3 .*prefix='
