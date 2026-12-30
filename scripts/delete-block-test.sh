#!/usr/bin/env bash
# Checks that the Ingress refuses to delete a video, however the path is written, and that
# nothing was erased. The id is the one of a real video: a hole in the block would show.
set -euo pipefail
source "$(dirname "$0")/lib.sh"
need curl jq kubectl kind
require_cluster

videos() { curl --silent --show-error --fail "$BASE_URL/api/videos" | jq -c 'map(.id) | sort'; }

objects="$(bucket_objects)"
before="$(videos)"
id="$(jq -r '.[0] // empty' <<<"$before")"
[[ -n "$id" && "$objects" -gt 0 ]] || die "no video to protect: run 'make smoke-test' first"

step "Trying to delete video $id through the Ingress"
for path in /api/video/delete /api/video/delete/ //api/video/delete /api//video/delete \
  /api/video/%64elete /api/video%2Fdelete /api/video/DELETE /api/video/./delete /admin/../api/video/delete; do
  code="$(curl --path-as-is --silent --output /dev/null --write-out '%{http_code}' \
    --request DELETE "$BASE_URL$path?id=$id")"
  [[ "$code" == 403 ]] || die "DELETE $path answered $code instead of 403"
  info "403  DELETE $path"
done

[[ "$(videos)" == "$before" ]] || die "the list of videos changed"
[[ "$(bucket_objects)" == "$objects" ]] || die "the bucket went from $objects to $(bucket_objects) objects"
step "Deletion is blocked: still $(jq length <<<"$before") video(s) and $objects objects"
