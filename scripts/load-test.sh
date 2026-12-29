#!/usr/bin/env bash
# Loads the backend, then the streamer, and records what the autoscaler does.
#
# Usage: scripts/load-test.sh [backend] [streamer]
# Writes samples.csv, windows.csv, events.txt and the raw output of hey in
# load-tests/results/<date>/. Fails unless each service goes 1 -> 3 -> 1 pods with only
# 200 answers, of the expected average size for the streamer.
set -euo pipefail
source "$(dirname "$0")/lib.sh"

SAMPLE_SECONDS="${SAMPLE_SECONDS:-5}"
WINDOWS="${WINDOWS:-12}" # of 10 s each
SCALE_DOWN_TIMEOUT=420
RESULTS="$ROOT/load-tests/results/$(date +%Y%m%d-%H%M%S)"
SAMPLE_COLUMNS="time,service,phase,replicas,ready,desired,cpu_percent_of_request,cpu_target_percent"
SAMPLE_COLUMNS+=",pod_cpu_millicores,dependency_cpu_millicores"

replicas() { kn get deployment "ginflix-$1" -o jsonpath='{.status.replicas}'; }

cpu_percent() {
  kn get hpa "ginflix-$1-hpa" -o jsonpath='{.status.currentMetrics[0].resource.current.averageUtilization}'
}

# CPU of the selected pods, in millicores, separated by semicolons.
pod_cpu() { kn top pods "$@" --no-headers 2>/dev/null | awk '{print $2 + 0}' | paste -sd ';' || true; }

# The streamer must be asked for an existing object: it answers 200 even when there is none.
choose_object() { # sets OBJECT and OBJECT_SIZE
  local video
  video="$(curl --silent --fail "$BASE_URL/api/videos" | jq -r 'sort_by(.created_at) | last | .title // empty')"
  [[ -n "$video" ]] || die "no video in the application: run 'make smoke-test' first"
  OBJECT="videos/$video/low0.ts"
  OBJECT_SIZE="$(curl --silent --fail --get --data-urlencode "file=$OBJECT" "$BASE_URL/stream" | wc -c)"
  [[ "$OBJECT_SIZE" -gt 0 ]] || die "$OBJECT is empty"
}

wait_idle() { # <service>: one pod, and a CPU metric to scale on
  local start=$SECONDS
  until [[ "$(replicas "$1")" == 1 && -n "$(cpu_percent "$1")" ]]; do
    (( SECONDS - start < SCALE_DOWN_TIMEOUT )) || die "ginflix-$1 is not back to one pod with a CPU metric"
    sleep 5
  done
}

sample() { # <service> <phase>: appends one line to samples.csv
  local dependency=mongo-0 state
  [[ "$1" == backend ]] || dependency=garage-0
  state="$(kn get "deployment/ginflix-$1" "hpa/ginflix-$1-hpa" -o json | jq -r '
    .items as [$deployment, $hpa]
    | [$deployment.status.replicas, ($deployment.status.readyReplicas // 0), $hpa.status.desiredReplicas,
       $hpa.status.currentMetrics[0].resource.current.averageUtilization,
       $hpa.spec.metrics[0].resource.target.averageUtilization] | map(. // "" | tostring) | join(",")')"
  echo "$(date +%s),$1,$2,$state,$(pod_cpu -l "app=ginflix-$1"),$(pod_cpu "$dependency")" >> "$RESULTS/samples.csv"
}

sample_times() { # <count> <service> <phase>
  local _
  for _ in $(seq "$1"); do sample "$2" "$3"; sleep "$SAMPLE_SECONDS"; done
}

start_job() { # <service> <target URL>
  kn delete job "$1-load-test" --ignore-not-found >/dev/null
  kubectl kustomize "$ROOT/load-tests" | kn create --dry-run=client -o json -f - |
    jq --arg job "$1-load-test" --arg target "$2" --arg windows "$WINDOWS" '
      (if .kind == "List" then .items[] else . end) | select(.metadata.name == $job)
      | .spec.template.spec.containers[0].env |= map(
          if .name == "TARGET_URL" then .value = $target
          elif .name == "WINDOWS" then .value = $windows else . end)' |
    kn apply -f - >/dev/null
}

job_status() { kn get job "$1-load-test" -o jsonpath='{.status.conditions[?(@.status=="True")].type}'; }

run_load() { # <service> <target URL>
  local start
  step "Load test of the $1"
  info "waiting for a single idle pod"
  wait_idle "$1"
  sample_times 4 "$1" before

  info "loading $2"
  start_job "$1" "$2"
  while [[ -z "$(job_status "$1")" ]]; do sample_times 1 "$1" load; done
  kn logs "job/$1-load-test" > "$RESULTS/hey-$1.txt"
  [[ "$(job_status "$1")" == *Complete* ]] || die "the load generator failed: see $RESULTS/hey-$1.txt"

  info "load finished, waiting for the scale-down"
  start=$SECONDS
  while [[ "$(replicas "$1")" != 1 ]] && (( SECONDS - start < SCALE_DOWN_TIMEOUT )); do
    sample_times 1 "$1" after
  done
  sample_times 3 "$1" after
  kn delete job "$1-load-test" >/dev/null
}

record_events() { # <start time>: decisions of the autoscaler since then
  kn get events --field-selector reason=SuccessfulRescale --sort-by=.lastTimestamp \
    -o custom-columns='TIME:.lastTimestamp,OBJECT:.involvedObject.name,MESSAGE:.message' |
    awk -v started="$1" 'NR == 1 || $1 >= started' > "$RESULTS/events.txt"
}

record_environment() {
  cat > "$RESULTS/environment.txt" <<EOF
date: $(date -u +%FT%TZ)
cpu: $(awk -F': ' '/model name/ {print $2; exit}' /proc/cpuinfo), $(nproc) threads visible
memory: $(awk '/MemTotal/ {printf "%.1f GiB", $2 / 1048576}' /proc/meminfo)
kubernetes: $(k version -o json 2>/dev/null | jq -r .serverVersion.gitVersion), kind $(kind version -q)
docker: $(docker version --format '{{.Server.Version}}')
streamed object: $OBJECT_SIZE bytes
EOF
}

main() {
  local services=("$@") service started
  [[ ${#services[@]} -gt 0 ]] || services=(backend streamer)
  need curl jq kubectl python3 docker
  require_cluster
  "$ROOT/scripts/deploy.sh" hpa
  choose_object
  mkdir -p "$RESULTS"
  echo "$SAMPLE_COLUMNS" > "$RESULTS/samples.csv"
  started="$(date -u +%FT%TZ)"

  for service in "${services[@]}"; do
    case "$service" in
      backend)  run_load backend "http://ginflix-backend:8080/api/videos" ;;
      streamer) run_load streamer "http://ginflix-streamer:8080/stream?file=$(jq -rn --arg o "$OBJECT" '$o | @uri')" ;;
      *)        die "unknown service '$service'" ;;
    esac
  done
  record_events "$started"
  record_environment

  step "Results, in $RESULTS"
  python3 "$ROOT/load-tests/summarize.py" "$RESULTS" --object-size "$OBJECT_SIZE"
}

main "$@"
