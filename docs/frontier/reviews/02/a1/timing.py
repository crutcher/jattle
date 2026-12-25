#!/usr/bin/env python3
"""A1's timings. From the repository's root:

    python3 docs/frontier/reviews/02/a1/timing.py run MAIN STREAM [BATCH...]   # MAIN, STREAM: the two proved binaries
    python3 docs/frontier/reviews/02/a1/timing.py julia JULIA                  # the yardstick
    python3 docs/frontier/reviews/02/a1/timing.py table                        # the tables, from results/*.txt

A batch is one program. Each round of it runs every arm once, in a new order, pinned to one core. A batch counts
(results/raw.txt) if the two identical runs of the recursion agree within 3% in median user time; else it goes to
results/spoiled.txt. The load is written beside each batch and throws nothing away."""
import hashlib
import math
import os
import pathlib
import random
import shutil
import statistics
import subprocess
import sys
import tempfile
import time

HERE = pathlib.Path(__file__).resolve().parent
RESULTS = HERE / "results"
CPU = "31"
APART = 0.03
# batch: rounds
BATCHES = {"fib": 21, "deep": 21, "prints": 21, "conformance": 21, "first_byte": 15, "loop": 15}
ARMS = ["machine", "recursion", "again", "main"]
FORECAST = {"fib": "1.00–1.10", "loop": "0.97–1.05", "deep": "0.70–0.95", "prints": "1.00–1.15", "conformance": "0.98–1.03"}
RATIOS = ["fib", "loop", "deep", "prints", "conformance"]


def uptime():
    return subprocess.run(["uptime"], capture_output=True, text=True).stdout.strip()


def measure(runner, folder, command):
    out, err = folder / "out", folder / "err"
    r = subprocess.run([runner, CPU, out, err, *command], capture_output=True, text=True, check=True)
    wall, user, sys_, rss, code = r.stdout.split()
    said = hashlib.sha256(out.read_bytes() + b"\0" + err.read_bytes() + b"\0" + code.encode()).hexdigest()[:12]
    return float(wall), float(user), float(sys_), int(rss), int(code), said


def first_byte(command):
    start = time.perf_counter()
    p = subprocess.Popen(["taskset", "-c", CPU, *command], stdout=subprocess.PIPE, stderr=subprocess.PIPE)
    head = os.read(p.stdout.fileno(), 1)
    first = time.perf_counter() - start
    rest = p.stdout.read()
    err = p.stderr.read()
    code = p.wait()
    said = hashlib.sha256(head + rest + b"\0" + err + b"\0" + str(code).encode()).hexdigest()[:12]
    return first, time.perf_counter() - start, code, said


def batch(name, commands, runner, folder, log):
    """commands: arm -> argv before the program."""
    rng = random.Random(name)
    log.append(f"# batch {name} start {time.strftime('%FT%T')} uptime: {uptime()}")
    programs = sorted(pathlib.Path("tests/conformance/run").glob("*.jl")) if name == "conformance" else [HERE / "programs" / f"{name}.jl"]
    programs = [os.path.relpath(p) for p in programs]
    differ = set()
    for n in range(1, BATCHES[name] + 1):
        arms = list(commands)
        rng.shuffle(arms)
        if name == "first_byte":
            for arm in arms:
                first, total, code, said = first_byte([*commands[arm], programs[0]])
                log.append(f"{name} {n} {arm} first_ms={first * 1000:.3f} total_s={total:.4f} exit={code} out={said}")
            continue
        sums = {arm: [0.0, 0.0, 0.0, 0, 0, hashlib.sha256()] for arm in arms}
        for program in programs:
            seen = set()
            rng.shuffle(arms)
            for arm in arms:
                wall, user, sys_, rss, code, said = measure(runner, folder, [*commands[arm], program])
                s = sums[arm]
                s[0], s[1], s[2], s[3], s[4] = s[0] + wall, s[1] + user, s[2] + sys_, max(s[3], rss), max(s[4], code)
                s[5].update(said.encode())
                seen.add(said)
            if len(seen) > 1:
                differ.add(program)
        for arm in commands:
            wall, user, sys_, rss, code, said = sums[arm]
            log.append(f"{name} {n} {arm} wall={wall:.4f} user={user:.6f} sys={sys_:.6f} rss_kb={rss} exit={code} out={said.hexdigest()[:12]}")
    log.append(f"# batch {name} end {time.strftime('%FT%T')} programs={len(programs)} differ={sorted(differ)} uptime: {uptime()}")


def noise(name, log):
    """How far the two runs of the recursion differ, as a share."""
    key = "total_s" if name == "first_byte" else "user"
    runs = {}
    for line in log:
        if not line.startswith("#"):
            _, _, arm, *fields = line.split()
            runs.setdefault(arm, []).append(float(dict(f.split("=") for f in fields)[key]))
    return abs(statistics.median(runs["again"]) / statistics.median(runs["recursion"]) - 1)


def with_tools(go):
    RESULTS.mkdir(exist_ok=True)
    with tempfile.TemporaryDirectory(dir=os.environ.get("A1_TMP")) as folder:
        folder = pathlib.Path(folder)
        runner = folder / "run"
        subprocess.run(["cc", "-O2", "-o", runner, HERE / "run.c"], check=True)
        go(runner, folder)


def run(main, stream, names):
    def go(runner, folder):
        for arm, source in [("machine", stream), ("recursion", stream), ("again", stream), ("main", main)]:
            shutil.copy(source, folder / arm)
        commands = {arm: [str(folder / arm)] for arm in ARMS}
        commands["machine"].append("--machine")
        for name in names or list(BATCHES):
            log = []
            batch(name, commands, runner, folder, log)
            apart = noise(name, log)
            log.append(f"# batch {name} recursion runs differ by {apart:.1%}: {'kept' if apart <= APART else 'spoiled'}")
            with open(RESULTS / ("raw.txt" if apart <= APART else "spoiled.txt"), "a") as f:
                f.write("\n".join(log) + "\n")
            print(log[-1], uptime(), flush=True)
    with_tools(go)


def julia(binary):
    def go(runner, folder):
        commands = {"min": [binary, "--startup-file=no", "--compile=min"], "default": [binary, "--startup-file=no"]}
        for name in ["empty", "fib", "loop"]:
            BATCHES[name] = 7
            log = []
            batch(name, commands, runner, folder, log)
            with open(RESULTS / "julia.txt", "a") as f:
                f.write("\n".join(log) + "\n")
            print(f"julia {name}: done; {uptime()}", flush=True)
    with_tools(go)


def read(file):
    rows = {}
    for line in (RESULTS / file).read_text().splitlines():
        if line.startswith("#"):
            continue
        name, _, arm, *fields = line.split()
        rows.setdefault(name, {}).setdefault(arm, []).append(dict(f.split("=") for f in fields))
    return rows


def spread(values, digits=3):
    q1, _, q3 = statistics.quantiles(values, n=4, method="inclusive")
    return f"{statistics.median(values):.{digits}f} | {min(values):.{digits}f} | {q1:.{digits}f}–{q3:.{digits}f}"


def table():
    rows = read("raw.txt")
    median = lambda name, arm, key="user": statistics.median(float(r[key]) for r in rows[name][arm])
    print("| Program | Arm | Runs | User s, median | min | middle half | sys s, median | wall s, median | Peak MB |")
    print("|---|---|---|---|---|---|---|---|---|")
    present = [name for name in RATIOS if name in rows]
    for name in present:
        for arm in ARMS:
            r = rows[name][arm]
            print(f"| {name} | {arm} | {len(r)} | {spread([float(x['user']) for x in r])} | {median(name, arm, 'sys'):.3f} "
                  f"| {median(name, arm, 'wall'):.3f} | {max(int(x['rss_kb']) for x in r) / 1024:.1f} |")
    print()
    print("| Program | Forecast | machine / recursion | recursion again / recursion (noise) | recursion / main (streaming) | peak memory, machine / recursion |")
    print("|---|---|---|---|---|---|")
    ratios = {}
    for name in present:
        ratios[name] = [median(name, "machine") / median(name, "recursion"), median(name, "again") / median(name, "recursion"),
                        median(name, "recursion") / median(name, "main")]
        memory = max(int(x["rss_kb"]) for x in rows[name]["machine"]) / max(int(x["rss_kb"]) for x in rows[name]["recursion"])
        print(f"| {name} | {FORECAST[name]} | {ratios[name][0]:.3f} | {ratios[name][1]:.3f} | {ratios[name][2]:.3f} | {memory:.2f} |")
    means = [math.prod(v[i] for v in ratios.values()) ** (1 / len(ratios)) for i in range(3)]
    print(f"| geometric mean | | {means[0]:.3f} | {means[1]:.3f} | {means[2]:.3f} | |")
    print()
    print("| First byte | Runs | ms, median | min | middle half | whole run s, median |")
    print("|---|---|---|---|---|---|")
    for arm in ARMS:
        r = rows["first_byte"][arm]
        print(f"| {arm} | {len(r)} | {spread([float(x['first_ms']) for x in r], 1)} | {median('first_byte', arm, 'total_s'):.2f} |")
    print()
    for name in rows:
        said = {(x["exit"], x["out"]) for arm in ARMS for x in rows[name][arm]}
        print(f"{name}: {'every arm and run printed the same' if len(said) == 1 else 'OUTPUTS DIFFER ' + str(said)}")
    if (RESULTS / "julia.txt").exists():
        j = read("julia.txt")
        print("\n| Julia 1.14.0-rc1 | Flags | Runs | User s, median | min | middle half | sys s, median | wall s, median | Peak MB |")
        print("|---|---|---|---|---|---|---|---|---|")
        for name, arms in j.items():
            for arm, r in arms.items():
                m = lambda k: statistics.median(float(x[k]) for x in r)
                print(f"| {name} | {'--compile=min' if arm == 'min' else 'default'} | {len(r)} | {spread([float(x['user']) for x in r])} "
                      f"| {m('sys'):.3f} | {m('wall'):.3f} | {max(int(x['rss_kb']) for x in r) / 1024:.1f} |")


if __name__ == "__main__":
    what, *rest = sys.argv[1:]
    if what == "run":
        run(rest[0], rest[1], rest[2:])
    elif what == "julia":
        julia(rest[0])
    else:
        table()
