#!/usr/bin/env bash
# From nothing to a working application, with a generated video.
set -euo pipefail
source "$(dirname "$0")/lib.sh"
need docker kind kubectl curl jq

"$ROOT/scripts/create-cluster.sh"
"$ROOT/scripts/load-images.sh"
"$ROOT/scripts/deploy.sh" local
"$ROOT/scripts/smoke-test.sh"

cat <<EOF

Ginflix is running:
    client interface   $BASE_URL/
    admin interface    $BASE_URL/admin/

    export KUBECONFIG=$KUBECONFIG    # to use kubectl on this cluster
    make clean                       # to delete it
EOF
