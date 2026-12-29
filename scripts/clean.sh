#!/usr/bin/env bash
# Deletes the "ginflix" kind cluster and its kubeconfig, and nothing else.
set -euo pipefail
source "$(dirname "$0")/lib.sh"
need kind
kind delete cluster --name "$CLUSTER"
rm -f "$ROOT/.kube/config" "$ROOT/.kube/config.lock"
