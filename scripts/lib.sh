# shellcheck shell=bash
# Shared settings and helpers. Sourced by the other scripts.

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
CLUSTER="ginflix"
NAMESPACE="ginflix"
HTTP_PORT="${HTTP_PORT:-8080}"
# shellcheck disable=SC2034 # used by the scripts that source this file
BASE_URL="http://localhost:${HTTP_PORT}"

# A kubeconfig of our own: the user's current context is never read nor changed.
export KUBECONFIG="$ROOT/.kube/config"

step() { printf '\n==> %s\n' "$*"; }
info() { printf '    %s\n' "$*"; }
die()  { printf 'error: %s\n' "$*" >&2; exit 1; }

need() {
  local tool
  for tool in "$@"; do
    command -v "$tool" >/dev/null || die "'$tool' is required but not installed"
  done
}

k() { kubectl --context "kind-$CLUSTER" "$@"; }
kn() { k -n "$NAMESPACE" "$@"; }

cluster_exists() { kind get clusters 2>/dev/null | grep -qx "$CLUSTER"; }

require_cluster() {
  cluster_exists || die "no '$CLUSTER' cluster: run 'make demo' first"
  mkdir -p "$ROOT/.kube"
  kind get kubeconfig --name "$CLUSTER" > "$KUBECONFIG"
  chmod 600 "$KUBECONFIG"
}

bucket_objects() { # number of objects in the in-cluster bucket
  kn exec garage-0 -- /garage bucket info video 2>/dev/null | awk '$1 == "Objects:" {print $2}'
}

wait_ready() { # the first start includes the download of the images, 300 MB for the backend alone
  local object
  for object in $(kn get deployments,statefulsets -o name); do
    kn rollout status "$object" --timeout=600s
  done
}
