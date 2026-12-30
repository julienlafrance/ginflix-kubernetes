# Third-party manifests

Each `upstream.yaml` is the unmodified upstream file; our differences are in the
`kustomization.yaml` next to it. Both projects are licensed under Apache-2.0 (`LICENSE` in each
directory). `scripts/check-third-party.sh` downloads the files again and compares them.

| Component | Version | Source | Our patch |
|---|---|---|---|
| ingress-nginx | controller-v1.15.1 | `https://raw.githubusercontent.com/kubernetes/ingress-nginx/controller-v1.15.1/deploy/static/provider/kind/deploy.yaml` | `nodeSelector` `ingress-ready: "true"` |
| metrics-server | v0.9.2 | `https://github.com/kubernetes-sigs/metrics-server/releases/download/v0.9.2/components.yaml` | argument `--kubelet-insecure-tls`; image pinned by digest |

ingress-nginx is retired: its repository is archived and v1.15.1 (March 2026) is the latest release. It is
kept here for a local demonstration only.
