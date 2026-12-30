# Known defects of the application images

The four images are course material; only the admin page was changed (last row of the table).
These defects were observed in the running
demonstration in December 2026. They cannot be fixed from the manifests, only contained.

## Deleting one video erases the whole bucket

The backend lists the files to delete with an empty prefix, which matches every object: its log shows
`prefix=` followed by nothing.
Output of `make delete-bug`, which calls the backend directly
([`results/delete-bug.txt`](../results/delete-bug.txt)):

```
before: 36 objects, 3 video(s) listed, 3 readable
after: 0 objects, 2 video(s) listed, 0 readable
```

The Ingress therefore answers 403 on `/api/video/delete`
([`ingress-deny-delete.yaml`](../manifests/base/ingress-deny-delete.yaml)), and the "Delete Video"
button of the admin page shows an error. `make delete-block-test` tries nine spellings of the path
and checks that the bucket is intact.

The block covers the Ingress only: a pod of the cluster, or `kubectl port-forward`, still reaches
the backend. Never point this application at a bucket that holds anything else.

To allow deletions again, once the image is fixed:

```bash
sed -i '/ingress-deny-delete.yaml/d' manifests/base/kustomization.yaml
scripts/deploy.sh local
KUBECONFIG=.kube/config kubectl -n ginflix delete ingress ginflix-ingress-deny-delete
```

`make test` then fails on purpose: remove the rule `blocks_deletion` from
`tests/check_manifests.py` as well.

## Others

| Defect | Consequence here |
|---|---|
| `/stream` answers 200 with an empty body when the object is missing or the storage is down | Status codes prove nothing: the smoke test and the load test check contents and sizes |
| A pod refuses a file name that it has already converted (`mkdir ...: file exists`) | The tests give each upload a new name |
| A conversion runs in the pod that received the upload. If that pod is removed, the video stays in the `processing` state ([checked for 90 s](../results/interrupted-conversion.txt)) | Autoscaling can interrupt a conversion: see the limits in the [README](../README.md#limits) |
| Both pages load `hls.js` from a public CDN, and the admin page `keycloak-js@latest` as well | The browser needs Internet access |
| Admin page v1.0 calls `crypto.randomUUID`, which browsers only provide on HTTPS and `localhost` | The manifests use v1.1, which has a fallback |
