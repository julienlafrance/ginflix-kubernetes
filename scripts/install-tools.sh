#!/usr/bin/env bash
# Downloads kind and kubectl (Linux amd64) at the versions used here, checks their checksums,
# and installs them. Usage: scripts/install-tools.sh [directory, /usr/local/bin by default]
set -euo pipefail
directory="${1:-/usr/local/bin}"
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
cd "$work"

curl -fsSLo kind https://github.com/kubernetes-sigs/kind/releases/download/v0.33.0/kind-linux-amd64
curl -fsSLo kubectl https://dl.k8s.io/release/v1.37.4/bin/linux/amd64/kubectl
sha256sum --check <<SUMS
aee6151561422756b764a4ae28e7f44cda5af5a9eead3cc9985112b1de8d8e0d  kind
dbb78632a3ce9f64c5dbe98bf4200d3063ef67f806745cdf95caf0e1497f4ca8  kubectl
SUMS

install=(install)
[[ -w "$directory" ]] || install=(sudo install)
"${install[@]}" kind kubectl "$directory"
