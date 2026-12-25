#!/usr/bin/env python3
"""A2's checks and counts; no timings (`timings.py` has those), so a busy machine doesn't matter.
From the repository's root, after building //crates/verne/cli/verne:verne_unproved:

    python3 docs/frontier/reviews/02/a2/measure.py roots        # the root programs, against rc1's output
    python3 docs/frontier/reviews/02/a2/measure.py memory       # peak memory and counts
    python3 docs/frontier/reviews/02/a2/measure.py conformance  # every program, never against always"""
import concurrent.futures
import os
import pathlib
import re
import shutil
import subprocess
import sys
import tempfile

HERE = pathlib.Path(__file__).parent
BUILT = "bazel-bin/crates/verne/cli/verne/verne_unproved"
FOLDERS = ["run", "reports", "unsupported", "syntax_errors"]
TRIGGERS = ["never", "store", "frames", "work"]


def run(binary, program, trigger, least=1024, evaluator="--machine", seconds=120):
    env = dict(os.environ, VERNE_GC=trigger, VERNE_GC_LEAST=str(least), VERNE_GC_COUNTS="1")
    # `time` forks from a small process: a child of Python starts with Python's own peak.
    r = subprocess.run(["/usr/bin/time", "-q", "-f", "PEAK %M", "prlimit", f"--cpu={seconds}", binary, evaluator, str(program)], capture_output=True, env=env, timeout=600)
    err = r.stderr.decode(errors="replace")
    peak = int(re.search(r"PEAK (\d+)", err)[1]) / 1024
    counts = {k: int(v) for k, v in re.findall(r"(\w+)=(\d+)", (re.search(r"^GC .*$", err, re.M) or [""])[0])}
    err = "".join(l for l in err.splitlines(True) if not l.startswith(("GC ", "PEAK ")))
    return r.returncode, r.stdout, err, peak, counts


def roots(binary, pool):
    jobs = {(p, t): pool.submit(run, binary, p, t, 1) for p in sorted((HERE / "roots").glob("*.jl")) for t in TRIGGERS + ["always"]}
    wrong = 0
    for (p, t), job in jobs.items():
        code, out, err, _, counts = job.result()
        if out != p.with_suffix(".out").read_bytes() or code:
            wrong += 1
            print(f"WRONG {p.stem} ({t}): exit {code}, {out[:80]!r}, {err[:160]!r}")
    print(f"roots: {len(jobs)} runs, {wrong} wrong")
    return wrong


def memory(binary, pool):
    jobs = {(p, t): pool.submit(run, binary, p, t) for p in sorted((HERE / "programs").glob("*.jl")) for t in TRIGGERS}
    print("| Program | Trigger | Peak MB | Collections | Most cells | Moved | Callers walked | Values looked at |")
    print("|---|---|---|---|---|---|---|---|")
    outs = {}
    for (p, t), job in jobs.items():
        code, out, err, peak, c = job.result()
        same = outs.setdefault(p, (code, out, err)) == (code, out, err) and code == 0
        print(f"| {p.stem} | {t}{'' if same else ' WRONG'} | {peak:.1f} | {c['collections']:,} | {c['most']:,} | {c['moved']:,} | {c['frames']:,} | {c['looked']:,} |")
    return 0


def conformance(binary, pool):
    programs = [p for f in FOLDERS for p in sorted(pathlib.Path("tests/conformance", f).rglob("*.jl"))]
    jobs = {(p, t): pool.submit(run, binary, p, t, 1, seconds=15) for p in programs for t in ["never", "always"]}
    differ, slow, collections, freed, cells = [], [], 0, 0, 0
    for p in programs:
        a, b = jobs[p, "never"].result(), jobs[p, "always"].result()
        if not b[4]:
            # Every move walks each waiting caller, so a deep recursion never ends: collect as the store doubles.
            slow.append(p.name)
            b = run(binary, p, "store", 1)
        if a[:3] != b[:3]:
            differ.append(str(p))
        collections += b[4].get("collections", 0)
        freed += b[4].get("freed", 0)
        cells += a[4].get("live", 0) > 0
    print(f"conformance: {len(programs)} programs, {cells} make objects, {collections:,} collections, {freed} cells freed, {len(differ)} differ {differ}, on doubling only: {slow}")
    return len(differ)


if __name__ == "__main__":
    with tempfile.TemporaryDirectory() as folder, concurrent.futures.ThreadPoolExecutor(8) as pool:
        binary = shutil.copy(BUILT, folder)
        os.chmod(binary, 0o755)
        sys.exit(min(1, sum({"roots": roots, "memory": memory, "conformance": conformance}[w](binary, pool) for w in sys.argv[1:])))
