#!/usr/bin/env python3
"""time.py MAIN NEXT [JULIA] [--only fib|loop]: `fib(27)` and A1's plain loop, five rounds each, every arm once a round in a new order,
pinned to one core; user seconds. A program counts if each pair of twins (the same binary under two names) agrees within
3%. JULIA is the reference's binary, run with --compile=min, its start-up included. Run it on a quiet machine."""
import pathlib
import random
import resource
import statistics
import subprocess
import sys

HERE = pathlib.Path(__file__).resolve().parent
args = sys.argv[1:]
only = args.pop(args.index("--only") + 1) if "--only" in args else ""
args = [a for a in args if a != "--only"]
main, new = args[:2]
arms = {"main": [main], "main again": [main], "next": [new], "next again": [new], "next --machine": [new, "--machine"]}
if len(args) > 2:
    arms["julia --compile=min"] = [args[2], "--startup-file=no", "--compile=min"]
load = lambda: pathlib.Path("/proc/loadavg").read_text().strip()
rng = random.Random(5)
for program in [p for p in ("fib", "loop") if only in ("", p)]:
    times, said = {a: [] for a in arms}, set()
    print(program, "load", load(), flush=True)
    for _ in range(5):
        order = list(arms)
        rng.shuffle(order)
        for a in order:
            before = resource.getrusage(resource.RUSAGE_CHILDREN).ru_utime
            done = subprocess.run(["taskset", "-c", "31", *arms[a], str(HERE / f"{program}.jl")], capture_output=True)
            times[a].append(resource.getrusage(resource.RUSAGE_CHILDREN).ru_utime - before)
            said.add((done.stdout, done.returncode))
    mid = {a: statistics.median(t) for a, t in times.items()}
    for a, t in times.items():
        print(f"  {a:20} median {mid[a]:8.3f} s  min {min(t):.3f}  max {max(t):.3f}  main/this {mid['main'] / mid[a]:.2f}")
    apart = [abs(mid[f"{a} again"] / mid[a] - 1) for a in ("main", "next")]
    print(f"  twins {apart[0]:.1%} and {apart[1]:.1%} apart: {'counts' if max(apart) <= 0.03 else 'DOES NOT COUNT'}; "
          f"outputs {'the same' if len(said) == 1 else 'DIFFER'}; load {load()}", flush=True)
