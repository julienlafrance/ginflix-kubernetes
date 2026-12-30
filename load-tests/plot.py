#!/usr/bin/env python3
"""Draws two figures of a load test from samples.csv and windows.csv. Needs matplotlib (3.11 used).

Usage: plot.py <results directory>
Writes overview.svg (pods and CPU) and details.svg (with throughput and latency) next to the data.
"""
import csv
import sys
from pathlib import Path

import matplotlib

matplotlib.use("Agg")
import matplotlib.pyplot as plt  # noqa: E402

BLUE, ORANGE, INK, MUTED, GRID, SURFACE = "#257de0", "#f47230", "#191919", "#666666", "#e7e7e7", "#ffffff"
WINDOW_SECONDS = 10
LINE = {"linewidth": 2, "marker": "o", "markersize": 5}


def read_csv(path):
    with open(path, newline="") as file:
        return list(csv.DictReader(file))


def plot_pods(axis, time, samples, _windows):
    axis.step(time, [int(sample["ready"]) for sample in samples], where="post", color=BLUE, linewidth=2)
    axis.set_ylim(0, 3.5)
    axis.set_yticks([0, 1, 2, 3])


def plot_cpu(axis, time, samples, _windows):
    known = [(t, float(s["cpu_percent_of_request"])) for t, s in zip(time, samples) if s["cpu_percent_of_request"]]
    axis.plot(*zip(*known), color=BLUE, linewidth=2)
    axis.set_ylim(0, axis.get_ylim()[1] * 1.1)
    target = float(samples[0]["cpu_target_percent"])
    axis.axhline(target, color=MUTED, linewidth=1, linestyle="--")
    axis.annotate(f"target {target:.0f} %", (0, target), xycoords=("axes fraction", "data"), xytext=(2, 3),
                  textcoords="offset points", color=MUTED, fontsize=9)


def plot_throughput(axis, _time, _samples, windows):
    axis.plot(window_middles(windows), [float(w["requests_per_second"]) for w in windows], **LINE, color=BLUE)
    axis.set_ylim(0, axis.get_ylim()[1] * 1.1)


def plot_latency(axis, _time, _samples, windows):
    for key, color, label in (("p95_ms", ORANGE, "95th percentile"), ("p50_ms", BLUE, "median")):
        axis.plot(window_middles(windows), [float(w[key]) for w in windows], **LINE, color=color, label=label)
    axis.set_ylim(0, axis.get_ylim()[1] * 1.1)
    axis.legend(frameon=False, fontsize=9, loc="upper right")


PANELS = [
    ("ready pods", plot_pods),
    ("CPU, % of request\n(average per pod)", plot_cpu),
    ("requests per second", plot_throughput),
    ("latency (ms)", plot_latency),
]


def window_middles(windows):
    origin = int(windows[0]["time"])
    return [int(w["time"]) - origin + WINDOW_SECONDS / 2 for w in windows]


def style(axis, load_end):
    axis.set_facecolor(SURFACE)
    axis.axvspan(0, load_end, color=GRID, alpha=0.45, linewidth=0, zorder=0)
    axis.grid(axis="y", color=GRID, linewidth=0.8)
    axis.set_axisbelow(True)
    axis.spines[["top", "right", "left"]].set_visible(False)
    axis.tick_params(length=0)


def draw(samples, windows, panels, output):
    """One column per service, one row per panel; time 0 is the start of the load."""
    services = list(dict.fromkeys(sample["service"] for sample in samples))
    figure, axes = plt.subplots(len(panels), len(services), figsize=(5 * len(services), 0.4 + 2.1 * len(panels)),
                                sharex="col", squeeze=False, facecolor=SURFACE)
    for column, service in enumerate(services):
        own_samples = [s for s in samples if s["service"] == service]
        own_windows = [w for w in windows if w["service"] == service]
        origin = int(own_windows[0]["time"])
        time = [int(s["time"]) - origin for s in own_samples]
        for axis, (_, plot) in zip(axes[:, column], panels):
            plot(axis, time, own_samples, own_windows)
            style(axis, int(own_windows[-1]["time"]) + WINDOW_SECONDS - origin)
        axes[0, column].set_title(f"{service} (shaded: load running)", loc="left", fontsize=11, color=INK)
        axes[-1, column].set_xlabel("seconds since the start of the load")
    for axis, (label, _) in zip(axes[:, 0], panels):
        axis.set_ylabel(label)
    figure.align_ylabels(axes[:, 0])
    figure.tight_layout()
    figure.savefig(output, facecolor=SURFACE, metadata={"Date": None})


def main():
    results = Path(sys.argv[1])
    samples, windows = read_csv(results / "samples.csv"), read_csv(results / "windows.csv")
    plt.rcParams.update({"font.size": 10, "text.color": INK, "axes.labelcolor": MUTED, "xtick.color": MUTED,
                         "ytick.color": MUTED, "axes.edgecolor": GRID, "svg.hashsalt": "ginflix"})
    draw(samples, windows, PANELS[:2], results / "overview.svg")
    draw(samples, windows, PANELS, results / "details.svg")


if __name__ == "__main__":
    main()
