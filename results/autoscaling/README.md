# Autoscaling measurements

One run of `make load-test` on 29 December 2026, on a virtual machine with 8 vCPUs (AMD EPYC 7B13)
and 15.5 GiB of memory that also ran the load generator, the database and the storage. See
`environment.txt`. Compare the shape, not the absolute values.

![Pods, CPU, throughput and latency over time](details.svg)

| | Backend, `/api/videos` | Streamer, one 1.17 MB segment |
|---|---|---|
| Load | 20 clients, 120 s | 30 clients, 120 s |
| Pods | 1, 3, then 1 | 1, 3, then 1 |
| Throughput, first window (1 pod) | 1,627 req/s | 162 req/s |
| Throughput, median of the last 7 windows (3 pods) | 6,126 req/s | 161 req/s |
| 95th percentile latency, first window | 71.7 ms | 301.1 ms |
| 95th percentile latency, median of the last 7 windows | 7.2 ms | 245.2 ms |
| HTTP codes | 200 only | 200 only |

- **Backend:** throughput rises with the pods, but the factor (3.8) flatters the autoscaler, because
  one pod alone performs badly here. The Go server starts one thread per processor of the machine
  (8) under a limit of 1 CPU, and is throttled in about 95 % of the scheduling periods. With
  `GOMAXPROCS=1`, a single pod serves 4,090 to 4,290 req/s instead of 1,670 (two runs each,
  20 s). The manifests do not set this variable.
- This also needs a MongoDB that can keep up: with its original limit of 500m CPU, three pods
  served no more requests than one (`../autoscaling-mongo-500m/`, same machine, same load).
- On a smaller machine (4 vCPUs, 7.7 GiB), the same test also goes from 1 to 3 pods and back, but
  the backend only goes from 2,651 to 2,791 req/s.
- **Streamer:** three pods bring little: the same throughput in this run, 16 % more in the other
  one, and faster slowest answers in both. The limit is elsewhere, and has not been identified.
- The first new pod is ready about 35 s after the start of the load, and the scale-down comes 50
  to 60 s after its end.

The streamer answers 200 even without a body, so the bytes received are checked too: on average,
each answer is at least as long as the segment. A few empty answers per window would go unnoticed.

Files: `samples.csv` (every 5 s: pods, CPU), `windows.csv` (every 10 s: throughput, latency, HTTP
codes), `events.txt` (decisions of the autoscaler), `hey-*.txt` (raw output). The figures
(`overview.svg`, `details.svg`) are drawn by `load-tests/plot.py`.
