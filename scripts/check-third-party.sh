#!/usr/bin/env bash
# Checks that third_party/*/upstream.yaml are identical to the files published upstream.
set -euo pipefail
source "$(dirname "$0")/lib.sh"
need curl awk
status=0
while IFS='|' read -r component url; do
  if curl --silent --show-error --fail --location "$url" | cmp - "$ROOT/third_party/$component/upstream.yaml"; then
    info "$component: identical to upstream"
  else
    status=1
  fi
done < <(awk -F' [|] ' '/^\| [a-z-]+ \|/ {gsub(/[|` ]/, "", $1); gsub(/`/, "", $3); print $1 "|" $3}' "$ROOT/third_party/README.md")
exit "$status"
