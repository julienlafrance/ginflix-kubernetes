#!/usr/bin/env bash
# Applies one overlay and waits for every workload.
# Usage: scripts/deploy.sh [local|hpa|external-s3]
set -euo pipefail
source "$(dirname "$0")/lib.sh"
need kubectl
require_cluster
overlay="${1:-local}"
dir="$ROOT/manifests/overlays/$overlay"
[[ -d "$dir" ]] || die "unknown overlay '$overlay'"

if [[ "$overlay" == external-s3 ]]; then
  [[ -f "$dir/secret.env" ]] || die "missing $dir/secret.env (copy secret.example.env and fill it in)"
  k apply -f "$ROOT/manifests/base/namespace.yaml" >/dev/null
  kn create secret generic ginflix-s3-credentials --from-env-file="$dir/secret.env" \
    --dry-run=client -o yaml | kn apply -f - >/dev/null
else
  "$ROOT/scripts/create-secrets.sh"
fi

if [[ "$overlay" == hpa ]]; then
  step "Installing metrics-server"
  k apply -k "$ROOT/third_party/metrics-server" >/dev/null
  k -n kube-system rollout status deployment/metrics-server --timeout=180s
else
  # An autoscaler left by the hpa overlay would override the fixed replica counts.
  kn delete hpa ginflix-backend-hpa ginflix-streamer-hpa --ignore-not-found >/dev/null
fi

step "Deploying the '$overlay' overlay (the first start downloads the images)"
k apply -k "$dir"
wait_ready
