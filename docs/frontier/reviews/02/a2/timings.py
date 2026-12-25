#!/usr/bin/env python3
"""A2's timings, all in one run, for a quiet machine (load under 4). From the repository's root, on a clean tree:

    python3 docs/frontier/reviews/02/a2/timings.py [ROUNDS [PROGRAM...]]    # 7 rounds of every program by default

Builds two unproved binaries, B4's (`origin/spike/rfc02-b4`, a `Vec` of cells and no collector) and this branch's. Each round
runs every program once in every way, one at a time, in a new order, so that a drift of the machine hits all alike. A time is
user CPU seconds. A ratio is the median over the rounds of the round's own ratio to `never`; the spread beside it
is the smallest and largest."""
import os
import pathlib
import random
import re
import shutil
import statistics
import subprocess
import sys
import tempfile

import measure

ROUNDS = int(sys.argv[1]) if len(sys.argv) > 1 else 7
LOAD = 4
# The program, and the brief's forecast for the time over `never`.
PROGRAMS = {
    "million": "0.95-1.05", "fib": "at most 1.02", "loop": "at most 1.02", "waiting": "bad with `store`", "list": "at most 1.3",
    "prints": "-", "grows": "-", "wide": "-", "one_object": "-", "large_cells": "-",
}
PROGRAMS = {p: f for p, f in PROGRAMS.items() if len(sys.argv) < 3 or p in sys.argv[2:]}
WAYS = ["b4", "never", "store", "frames", "work"]
# 1,000 collections that each look at 90,000 callers' values: once is enough to see it.
ONCE = {("waiting", "store"), ("wide", "store"), ("wide", "frames")}


def seconds(binary, program, trigger):
    env = dict(os.environ, VERNE_GC=trigger)
    r = subprocess.run(["/usr/bin/time", "-q", "-f", "TIME %U", binary, "--machine", str(measure.HERE / "programs" / f"{program}.jl")], capture_output=True, env=env)
    assert r.returncode == 0, (program, trigger, r.stderr[:300])
    return float(re.search(rb"TIME ([\d.]+)", r.stderr)[1])


load = os.getloadavg()[0]
if load >= LOAD and "A2_ANY_LOAD" not in os.environ:
    sys.exit(f"load {load:.1f}: wait until it is under {LOAD}")
with tempfile.TemporaryDirectory() as folder:
    folder = pathlib.Path(folder)
    ours, b4 = measure.build("a2", folder), measure.build_b4(folder)
    times = {}
    for n in range(ROUNDS):
        jobs = [(p, w) for p in PROGRAMS for w in WAYS if n == 0 or (p, w) not in ONCE]
        random.shuffle(jobs)
        for p, w in jobs:
            times.setdefault((p, w), []).append(seconds(b4 if w == "b4" else ours, p, "never" if w == "b4" else w))
        print(f"round {n + 1} of {ROUNDS}, load {os.getloadavg()[0]:.1f}", file=sys.stderr, flush=True)
print(f"| Program | Forecast | `never`, s | {' | '.join(f'`{w}`' for w in WAYS if w != 'never')} |")
print("|---|---|---|" + "---|" * (len(WAYS) - 1))
for p, forecast in PROGRAMS.items():
    base = times[p, "never"]
    cells = []
    for w in WAYS:
        if w != "never":
            ratios = [a / b for a, b in zip(times[p, w], base)]
            cells.append(f"{statistics.median(ratios):.2f} ({min(ratios):.2f}-{max(ratios):.2f})" if len(ratios) > 1 else f"{ratios[0]:.2f}, once")
    print(f"| {p} | {forecast} | {statistics.median(base):.2f} | {' | '.join(cells)} |")
