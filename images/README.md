# Application images

The Ginflix application images are course material and are **not** distributed here.
`make demo` expects them in this directory (or in `IMAGES_DIR`), as `docker save` archives:

- `ginflix-backend.tar`
- `ginflix-streamer.tar`
- `ginflix-frontend.tar`
- `ginflix-frontend-admin.tar`

The admin interface exists in two versions. The manifests expect v1.1; the script cannot check the
version, and tags whatever archive it finds. v1.0 also works on `http://localhost`, but uploads fail
when the page is opened over plain HTTP under another host name.

`scripts/load-images.sh` loads them, tags them `localhost/ginflix-*` (the names used in
`manifests/base/kustomization.yaml`) and copies them into the kind nodes. The `localhost/`
prefix guarantees that a missing image is never looked up on a public registry.
