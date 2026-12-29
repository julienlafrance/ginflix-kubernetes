#!/usr/bin/env bash
# Writes an object to the S3 storage from inside the cluster, reads it back, compares, and
# checks that an unsigned request is refused.
set -euo pipefail
source "$(dirname "$0")/lib.sh"
need kubectl
require_cluster

step "S3 round trip"
kn delete job s3-check --ignore-not-found >/dev/null
kn apply -f "$ROOT/tests/s3-check-job.yaml" >/dev/null
if ! kn wait --for=condition=complete job/s3-check --timeout=120s >/dev/null; then
  kn logs job/s3-check --tail=30 || true
  die "S3 round trip failed"
fi
kn logs job/s3-check | sed 's/^/    /'
kn delete job s3-check >/dev/null
