#!/usr/bin/env python3
"""A2's checks and counts; no timings (`timings.py` has those), so a busy machine doesn't matter.
From the repository's root, after building //crates/verne/cli/verne:verne_unproved:

    python3 docs/frontier/reviews/02/a2/measure.py roots        # the root programs, against rc1's output
    python3 docs/frontier/reviews/02/a2/measure.py memory       # peak memory and counts
    python3 docs/frontier/reviews/02/a2/measure.py conformance  # every program, never against always
    python3 docs/frontier/reviews/02/a2/measure.py before       # every program, against B4's binary"""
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


def build(name, out):
    subprocess.run(["nice", "-n", "19", "bazel", "build", "//crates/verne/cli/verne:verne_unproved"], check=True, capture_output=True)
    shutil.copy(BUILT, out / name)
    (out / name).chmod(0o755)
    return out / name


def build_b4(out):
    """The binary before this spike, from the branch it started from; then this branch's code is back."""
    assert not subprocess.run(["git", "status", "--porcelain", "crates"], capture_output=True, text=True).stdout, "commit first"
    try:
        subprocess.run(["git", "checkout", "-q", "origin/spike/rfc02-b4", "--", "crates"], check=True)
        return build("b4", out)
    finally:
        subprocess.run(["git", "checkout", "-q", "HEAD", "--", "crates"], check=True)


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
    differ, collections, freed, cells = [], 0, 0, 0
    for p in programs:
        a, b = jobs[p, "never"].result(), jobs[p, "always"].result()
        if a[:3] != b[:3]:
            differ.append(str(p))
        collections += b[4].get("collections", 0)
        freed += b[4].get("freed", 0)
        cells += a[4].get("live", 0) > 0
    print(f"conformance: {len(programs)} programs, {cells} make objects, {collections:,} collections, {freed} cells freed, {len(differ)} differ {differ}")
    return len(differ)


def before(binary, pool):
    """This branch against B4's binary, on both evaluators, nothing collected: the store alone changes nothing."""
    b4 = build_b4(pathlib.Path(binary).parent)
    programs = [p for f in FOLDERS for p in sorted(pathlib.Path("tests/conformance", f).rglob("*.jl"))]
    jobs = {(p, e): (pool.submit(run, b4, p, "never", evaluator=e), pool.submit(run, binary, p, "never", evaluator=e)) for p in programs for e in ["--machine", "--recursion"]}
    differ = [f"{p} {e}" for (p, e), (a, b) in jobs.items() if a.result()[:3] != b.result()[:3]]
    print(f"against B4: {len(jobs)} runs, {len(differ)} differ {differ}")
    return len(differ)


if __name__ == "__main__":
    with tempfile.TemporaryDirectory() as folder, concurrent.futures.ThreadPoolExecutor(8) as pool:
        binary = shutil.copy(BUILT, folder)
        os.chmod(binary, 0o755)
        sys.exit(min(1, sum({"roots": roots, "memory": memory, "conformance": conformance, "before": before}[w](binary, pool) for w in sys.argv[1:])))
