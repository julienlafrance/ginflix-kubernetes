#!/usr/bin/env bash
# Form only: YAML style, shell scripts, and Kubernetes schemas. No cluster needed.
set -euo pipefail
source "$(dirname "$0")/lib.sh"
source "$ROOT/scripts/tools.sh"
need docker kubectl
cd "$ROOT"

step "yamllint"
yamllint --strict .
info "ok"

step "shellcheck"
shellcheck --external-sources --source-path=SCRIPTDIR --severity=style scripts/*.sh
info "ok"

step "kubeconform (schemas of Kubernetes 1.37.0)"
for dir in third_party/* manifests/overlays/* load-tests; do
  [[ -f "$dir/kustomization.yaml" ]] || continue
  printf '    %s: ' "$dir"
  kubectl kustomize "$dir" | kubeconform -strict -summary -kubernetes-version 1.37.0 -skip CustomResourceDefinition -
done
printf '    tests/s3-check-job.yaml: '
kubeconform -strict -summary -kubernetes-version 1.37.0 - < tests/s3-check-job.yaml
