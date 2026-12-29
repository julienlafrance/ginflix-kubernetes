#!/usr/bin/env python3
"""Turns the raw output of hey into windows.csv, and checks the run.

Exit code 1 unless every service went from 1 to 3 pods and back to 1, with nothing but
200 answers, of the expected average size for the streamer. Standard library only.
"""
import argparse
import csv
import re
import sys
from pathlib import Path

FIELDS = ["time", "service", "window", "requests_per_second", "average_ms", "p50_ms", "p95_ms", "p99_ms",
          "bytes_per_request", "status_codes", "errors"]


def number(pattern, text, factor=1.0):
    match = re.search(pattern, text)
    return round(float(match.group(1)) * factor, 3) if match else ""


def parse(service, text):
    blocks = re.split(r"^### window (\d+) start (\d+)$", text, flags=re.M)[1:]
    for window, start, body in zip(blocks[0::3], blocks[1::3], blocks[2::3]):
        codes = re.findall(r"^\s+\[(\d{3})\]\s+(\d+) responses", body, flags=re.M)
        # Bytes received on the network, so protocol headers are included.
        answers = sum(int(count) for _, count in codes)
        received = number(r"### received (\d+) bytes", body) or 0
        errors = body.split("Error distribution:")[1] if "Error distribution:" in body else ""
        yield {
            "time": start,
            "service": service,
            "window": window,
            "requests_per_second": number(r"Requests/sec:\s+([\d.]+)", body),
            "average_ms": number(r"Average:\s+([\d.]+) secs", body, 1000),
            "p50_ms": number(r"50% in ([\d.]+) secs", body, 1000),
            "p95_ms": number(r"95% in ([\d.]+) secs", body, 1000),
            "p99_ms": number(r"99% in ([\d.]+) secs", body, 1000),
            "bytes_per_request": int(received / answers) if answers else 0,
            "status_codes": ";".join(f"{code}:{count}" for code, count in codes),
            "errors": sum(int(count) for count in re.findall(r"^\s+\[(\d+)\]\s", errors, flags=re.M)),
        }


def check(service, windows, samples, object_size):
    problems = []
    if not windows:
        return ["no load window recorded"]
    if any(not re.fullmatch(r"200:\d+", w["status_codes"]) for w in windows):
        problems.append("answers other than 200")
    if any(w["errors"] for w in windows):
        problems.append(f"{sum(w['errors'] for w in windows)} failed requests")
    if service == "streamer" and any(w["bytes_per_request"] < object_size for w in windows):
        problems.append(f"answers shorter than the {object_size} bytes of the object")
    counts = [int(s["ready"]) for s in samples]
    if (counts[0], max(counts), counts[-1]) != (1, 3, 1):
        problems.append(f"ready pods went {counts[0]} -> {max(counts)} -> {counts[-1]}, expected 1 -> 3 -> 1")
    return problems


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("results", type=Path)
    parser.add_argument("--object-size", type=int, required=True)
    args = parser.parse_args()

    with open(args.results / "samples.csv", newline="") as file:
        samples = list(csv.DictReader(file))
    services = list(dict.fromkeys(sample["service"] for sample in samples))
    failed, rows = False, []
    for service in services:
        windows = list(parse(service, (args.results / f"hey-{service}.txt").read_text()))
        rows += windows
        own = [sample for sample in samples if sample["service"] == service]
        problems = check(service, windows, own, args.object_size)
        failed |= bool(problems)
        print(f"    {service}: {'FAIL ' + '; '.join(problems) if problems else 'ok   1 -> 3 -> 1 pods, only 200 answers'}")
        if windows:
            first, last = windows[0], windows[-1]
            for label, w in (("first window", first), ("last window", last)):
                print(f"        {label}: {w['requests_per_second']} req/s, p50 {w['p50_ms']} ms, p95 {w['p95_ms']} ms")
    with open(args.results / "windows.csv", "w", newline="") as file:
        writer = csv.DictWriter(file, FIELDS)
        writer.writeheader()
        writer.writerows(rows)
    sys.exit(failed)


if __name__ == "__main__":
    main()
