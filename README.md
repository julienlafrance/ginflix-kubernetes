# Ginflix on Kubernetes

> Provisional README. The full documentation comes later.

Kubernetes manifests for a small video streaming platform: a backend that converts uploads to
HLS, a streamer, two web interfaces, MongoDB, and S3 storage inside the cluster (Garage).

![Architecture](docs/architecture.svg)

## Try it

Requirements: Linux amd64, Docker, kind 0.33, kubectl 1.37, make, curl, jq (python3
for the tests), about 13 GB of disk, and the four application images as archives in `images/`
(they are not distributed: see `images/README.md`).

```bash
make demo        # creates the kind cluster "ginflix", deploys, uploads a generated video, checks it
make smoke-test  # replays the end-to-end checks
make load-test   # autoscaling from 1 to 3 pods and back
make clean       # deletes the cluster
```

Client interface: <http://localhost:8080/>. Admin interface: <http://localhost:8080/admin/>.

The measured autoscaling run is in [`results/autoscaling/`](results/autoscaling/).

Start reading at `manifests/base/`, then `manifests/overlays/hpa/`, `scripts/smoke-test.sh` and
`tests/check_manifests.py`.

## Known problems of the application images

These come from the images, which this repository does not build:

- **Deleting one video erases every object of the S3 bucket.** The backend looks for the files of
  the video with an empty prefix. The other videos stay listed but can no longer be played. Never
  point this application at a bucket that holds anything else.
- `/stream` answers 200 with an empty body when an object is missing.
- Uploading the same file name twice can fail: converted files are kept in the pod.
- A conversion runs inside the pod that received the upload. If that pod is removed, the video
  stays in the `processing` state for ever and cannot be retried.

There is no authentication and no TLS: this is a local demonstration.
