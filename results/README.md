# Measurements

Produced by `make load-test`, `make gomaxprocs-test` and `make delete-bug` on 29 and 30 December
2026, on a virtual machine with 8 vCPUs (AMD EPYC 7B13) and 15.5 GiB unless a row says otherwise.
It also ran the load generator, the database and the storage. Compare the shape of the curves, not the absolute values.

## Autoscaling

![Pods, CPU, throughput and latency over time](autoscaling/details.svg)

Each service is loaded for 120 s, in twelve windows of 10 s (`WINDOWS` changes their
number): 20 clients on `/api/videos` for the backend, 30 clients on one video segment of about
1.2 MB for the streamer. In every run below, both services went from 1 to 3 pods and back to 1, and
every answer was a 200.

| Run | Service | Req/s, 1 pod | Req/s, 3 pods | Ratio | p95, 1 pod | p95, 3 pods |
|---|---|---|---|---|---|---|
| `autoscaling/` (the figure) | backend | 1,627 | 6,126 | 3.8 | 71.7 ms | 7.2 ms |
| | streamer | 162 | 161 | 1.0 | 301 ms | 245 ms |
| `autoscaling-repeat/`, next day | backend | 1,824 | 7,254 | 4.0 | 70.7 ms | 5.8 ms |
| | streamer | 177 | 192 | 1.1 | 299 ms | 201 ms |
| `autoscaling-4vcpu/`, 4 vCPUs, 7.7 GiB | backend | 2,651 | 2,791 | 1.05 | 26.9 ms | 17.3 ms |
| | streamer | 152 | 143 | 0.9 | 299 ms | 279 ms |
| `autoscaling-4vcpu-repeat/`, 4 vCPUs, 15.5 GiB, 80 s of load | backend | 2,452 | 2,931 | 1.2 | 25.5 ms | 17.4 ms |
| | streamer | 152 | 134 | 0.9 | 280 ms | 293 ms |
| `autoscaling-4vcpu-repeat2/`, same machine, 80 s of load | backend | 2,731 | 2,587 | 0.95 | 25.7 ms | 19.6 ms |
| | streamer | 141 | 127 | 0.9 | 297 ms | 318 ms |
| `autoscaling-mongo-500m/`, MongoDB limited to 500m | backend | 1,594 | 1,424 | 0.9 | 76.1 ms | 75.4 ms |
| | streamer | 142 | 164 | 1.2 | 398 ms | 242 ms |

"1 pod" is the first window, "3 pods" the median of the last seven (the last four for
the 80 s runs).

- **Three pods serving more than three times the requests of one** means that the single pod is
  handicapped. It is throttled in 95 to 98 % of the CPU scheduling periods: the Go runtime starts one
  thread per processor of the machine, 8 here, under a limit of 1 CPU. With `GOMAXPROCS=1`, one
  pod serves 2.8 to 2.9 times more: 4,679 to 4,725 req/s instead of 1,588 to 1,694 in the first
  series, 3,832 to 3,974 instead of 1,390 to 1,400 in the second (`gomaxprocs.txt`). The manifests do
  not set this variable, so the figures above include the handicap.
- **On 4 vCPUs the backend gains between -5 % and +20 %.** The pods, MongoDB and the load generator share
  four processors. One pod alone does better there than on 8 vCPUs, which fits the explanation
  above (4 threads instead of 8), but this was not tested separately. Two more
  80 s runs were made and their data not kept: from the first to the last window, the backend went
  from 2,617 to 2,877 and from 2,280 to 2,644 req/s.
- **MongoDB comes first.** With its original limit of 500m, three backends served no more requests
  than one. The `hpa` overlay gives it 2 CPUs. To replay that run, set the limit back in
  `manifests/overlays/hpa/resources.yaml`.
- **The streamer does not scale.** The gain in throughput stays between -12 % and +16 %; on 8
  vCPUs, the 95th percentile latency drops by 19 to 39 %. The bottleneck has not been identified.
- **Compare ratios within a run, not rates between runs.** `/api/videos` lists every video, so the
  size of its answer depends on what had been uploaded: from about 600 to 1,340 bytes, see
  `bytes_per_request`. In particular the 500m run had larger answers (892 bytes) than the first one.
- **Reaction time:** in these runs the second pod was ready 24 to 48 s after the start of the
  load, and the last extra pod left about 50 to 80 s after its end.

The streamer answers 200 even without a body, so the bytes received are checked too: on average,
each answer is at least as long as the segment. A few empty answers per window would go unnoticed.

## Files

- `samples.csv`: every 5 s, pods and CPU; `windows.csv`: every 10 s, throughput, latency, codes.
- `events.txt`: decisions of the autoscaler; `environment.txt`: machine and versions.
- `hey-*.txt`: raw output of the load generator, for `autoscaling/` and `autoscaling-4vcpu/` only.
- `autoscaling/overview.svg` and `details.svg`: drawn by `load-tests/plot.py` (matplotlib).
- `clean-machine.txt`: the main targets of the Makefile, timed on a new virtual machine with 4 vCPUs.
- `conversion-memory.txt`: peak memory of a backend pod during a conversion.
- `interrupted-conversion.txt`: status of a video whose pod was deleted during the conversion.
- `gomaxprocs.txt`: one backend pod, with and without `GOMAXPROCS=1`.
- `delete-bug.txt`: what deleting one video does to the bucket (see
  [`docs/image-defects.md`](../docs/image-defects.md)).
