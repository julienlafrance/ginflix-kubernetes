#!/usr/bin/env bash
# Creates the kind cluster "ginflix" (if needed) and installs the Ingress controller.
set -euo pipefail
source "$(dirname "$0")/lib.sh"
need docker kind kubectl

docker info >/dev/null 2>&1 || die "cannot talk to Docker: is it running, and are you allowed to use it?"

if cluster_exists; then
  step "Cluster '$CLUSTER' already exists, reusing it"
else
  step "Creating the kind cluster '$CLUSTER' (http://localhost:$HTTP_PORT)"
  mkdir -p "$ROOT/.kube"
  sed "s/hostPort: 8080/hostPort: $HTTP_PORT/" "$ROOT/kind/cluster.yaml" |
    kind create cluster --config - --wait 120s
fi
require_cluster

step "Installing the Ingress controller"
k apply -k "$ROOT/third_party/ingress-nginx" >/dev/null
# "rollout status" is not enough: this Deployment tolerates one unavailable pod out of one.
k -n ingress-nginx wait --for=condition=ready pod -l app.kubernetes.io/component=controller --timeout=180s
# Every Ingress goes through an admission webhook, usable a few seconds later: try one.
start=$SECONDS
until error="$(k create ingress webhook-probe --class=nginx --rule="webhook-probe.invalid/=none:80" \
  --dry-run=server 2>&1 >/dev/null)"; do
  (( SECONDS - start < 120 )) || die "the Ingress admission webhook does not answer: $error"
  sleep 2
done
info "admission webhook ready"
