#!/usr/bin/env bash
# Rules checked on the rendered manifests, without a cluster (see tests/check_manifests.py).
set -euo pipefail
source "$(dirname "$0")/lib.sh"
source "$ROOT/scripts/tools.sh"
need docker kubectl python3

step "Checking the rendered overlays"
for overlay in local hpa external-s3; do
  kubectl kustomize "$ROOT/manifests/overlays/$overlay" | yq_json | python3 "$ROOT/tests/check_manifests.py" "$overlay"
done

step "Negative control: a memory request above its limit must be caught"
if yq_json < "$ROOT/tests/fixtures/inverted-memory.yaml" | python3 "$ROOT/tests/check_manifests.py" fixture; then
  die "the faulty manifest was accepted"
fi
info "ok   refused"
