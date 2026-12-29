#!/usr/bin/env bash
# What can be checked on a real API server without the application images: the server accepts
# every overlay, refuses the faulty manifest, and the in-cluster S3 storage works.
# The application itself is NOT started.
set -euo pipefail
source "$(dirname "$0")/lib.sh"
source "$ROOT/scripts/tools.sh"
need docker kind kubectl

"$ROOT/scripts/create-cluster.sh"
"$ROOT/scripts/create-secrets.sh"

for overlay in local hpa external-s3; do
  step "Server-side validation of '$overlay'"
  k apply -k "$ROOT/manifests/overlays/$overlay" --dry-run=server
done

step "Negative control: the server must refuse a memory request above its limit"
if output="$(k apply -f "$ROOT/tests/fixtures/inverted-memory.yaml" --dry-run=server 2>&1)"; then
  die "the faulty manifest was accepted"
fi
grep -o 'must be less than or equal to memory limit.*' <<<"$output" || die "refused for another reason: $output"

step "Starting the storage only"
kubectl kustomize "$ROOT/manifests/overlays/local" |
  yq_select '.metadata.name == "garage" or .kind == "ConfigMap"' | k apply -f -
kn rollout status statefulset/garage --timeout=180s
"$ROOT/scripts/s3-check.sh"
step "Server checks passed (the application itself was not started)"
