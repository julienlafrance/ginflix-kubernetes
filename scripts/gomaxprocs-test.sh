#!/usr/bin/env bash
# Compares one backend pod with the default GOMAXPROCS (one thread per processor of the machine)
# and with GOMAXPROCS=1, under the CPU limit of the hpa overlay. Two runs of 20 s each.
set -euo pipefail
source "$(dirname "$0")/lib.sh"
need kubectl kind
require_cluster

HEY="$(kubectl kustomize "$ROOT/load-tests" | awk '$1 == "image:" {print $2; exit}')"

throttled() { # periods, then throttled periods, of the only backend pod
  # shellcheck disable=SC2016 # $2 belongs to awk
  kn exec deployment/ginflix-backend -- awk '/^nr_(periods|throttled)/ {printf "%s ", $2}' /sys/fs/cgroup/cpu.stat
}

measure() { # <label> <argument of "kubectl set env">
  local before after rate
  kn set env deployment/ginflix-backend "$2" >/dev/null
  kn rollout status deployment/ginflix-backend >/dev/null
  until [[ "$(kn get pods -l app=ginflix-backend --no-headers | wc -l)" == 1 ]]; do sleep 2; done
  read -r -a before <<<"$(throttled)"
  rate="$(kn run gomaxprocs-load --rm --stdin --restart=Never --image="$HEY" --command -- \
    /hey -c 20 -z 20s http://ginflix-backend:8080/api/videos 2>/dev/null | awk '/Requests\/sec/ {print $2}')"
  read -r -a after <<<"$(throttled)"
  info "$1: $rate req/s, throttled in $((after[1] - before[1])) of $((after[0] - before[0])) periods"
}

"$ROOT/scripts/deploy.sh" hpa >/dev/null
kn delete hpa ginflix-backend-hpa >/dev/null
kn scale deployment/ginflix-backend --replicas=1 >/dev/null
trap 'kn set env deployment/ginflix-backend GOMAXPROCS- >/dev/null; "$ROOT/scripts/deploy.sh" hpa >/dev/null' EXIT

step "One backend pod, limit of 1 CPU, $(nproc) processors, 20 clients"
for run in 1 2; do
  measure "run $run, default     " GOMAXPROCS-
  measure "run $run, GOMAXPROCS=1" GOMAXPROCS=1
done
