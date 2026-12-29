#!/usr/bin/env bash
# Copies the application images named "localhost/..." in the manifests into the kind nodes,
# from the archives of IMAGES_DIR. Images that name a registry are left to Kubernetes.
set -euo pipefail
source "$(dirname "$0")/lib.sh"
need docker kind kubectl
require_cluster
IMAGES_DIR="${IMAGES_DIR:-$ROOT/images}"

step "Loading the application images"
mapfile -t images < <(kubectl kustomize "$ROOT/manifests/base" | awk '$1 == "image:" && $2 ~ /^localhost\// {print $2}' | sort -u)
if [[ ${#images[@]} -eq 0 ]]; then
  info "every image comes from a registry, nothing to load"
  exit 0
fi

for image in "${images[@]}"; do
  if docker image inspect "$image" >/dev/null 2>&1; then
    info "$image: already in Docker"
    continue
  fi
  name="${image#localhost/}"; name="${name%%:*}"
  archive="$IMAGES_DIR/$name.tar"
  [[ -f "$archive" ]] || die "missing $archive (see images/README.md)"
  loaded="$(docker load --input "$archive" | sed -n 's/^Loaded image: //p' | head -n 1)"
  [[ -n "$loaded" ]] || die "$archive contains no tagged image"
  docker tag "$loaded" "$image"
  info "$image: loaded from $archive"
done

kind load docker-image --name "$CLUSTER" "${images[@]}" 2>&1 | sed 's/^/    /'
