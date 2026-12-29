#!/usr/bin/env bash
# Generates the S3 key and the Garage RPC secret, once, directly in the cluster.
# Nothing is written to disk, and existing Secrets are kept.
set -euo pipefail
source "$(dirname "$0")/lib.sh"
need kubectl od
require_cluster

random_hex() { od -An -N "$1" -tx1 /dev/urandom | tr -d ' \n'; }

create_secret() { # <name>, key=value lines on stdin
  if kn get secret "$1" >/dev/null 2>&1; then
    info "$1: already exists, kept"
  else
    kn create secret generic "$1" --from-env-file=/dev/stdin
  fi
}

step "Generating the secrets"
k apply -f "$ROOT/manifests/base/namespace.yaml" >/dev/null
printf 'GARAGE_ACCESS_KEY=GK%s\nGARAGE_SECRET_KEY=%s\n' "$(random_hex 12)" "$(random_hex 32)" |
  create_secret ginflix-s3-credentials
printf 'GARAGE_RPC_SECRET=%s\n' "$(random_hex 32)" | create_secret garage-rpc
