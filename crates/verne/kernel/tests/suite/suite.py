#!/usr/bin/env python3
"""Runs Julia's own test files on the kernel and on rc1, statement by statement, and compares how many tests pass.

    suite.py KERNEL IMAGE JULIA NATIVE [--jobs N] [--seconds N] [--skips N] FILE...

IMAGE has `Test` and `Random` in it (`export.sh JULIA OUT Test Random`). A statement at which the kernel stops ("not supported",
"gave up") is left out and the file is run again, at most --skips times, and for at most --seconds in all. NATIVE is a folder that keeps rc1's results.
"""
import argparse, os, re, subprocess, time
from concurrent.futures import ThreadPoolExecutor, as_completed

here = os.path.dirname(os.path.abspath(__file__))
driver = os.path.join(here, "driver.jl")


def counts(text):
    """What each statement added: {statement: (passed, failed, threw, how it ended)}, the last one begun, and whether the end came."""
    done, before, begun = {}, (0, 0, 0), 0
    for line in text.splitlines():
        if m := re.match(r"START (\d+)$", line):
            begun = int(m[1])
        elif m := re.match(r"DONE (\d+) (\d+) (\d+) (\d+)(.*)$", line):
            now = tuple(int(x) for x in m.group(2, 3, 4))
            done[int(m[1])] = tuple(a - b for a, b in zip(now, before)) + (m[5],)
            before = now
    return done, begun, re.search(r"^END (\d+)$", text, re.M)


def run(command, path, skip, seconds, cwd):
    env = dict(os.environ, SUITE_FILE=path, SUITE_SKIP=",".join(map(str, skip)))
    try:
        r = subprocess.run(command, env=env, cwd=cwd, stdin=subprocess.DEVNULL, capture_output=True, timeout=seconds)
        return r.stderr.decode(errors="replace")
    except subprocess.TimeoutExpired as e:
        return (e.stderr or b"").decode(errors="replace") + "\nkernel: gave up: out of time\n"


def one(path, a):
    name = os.path.basename(path)[:-3]
    keep = os.path.join(a.native, name + ".txt")
    if not os.path.exists(keep):
        text = run([a.julia, "--startup-file=no", "--history-file=no", driver], path, [], 600, os.path.dirname(path))
        open(keep, "w").write(text)
    native, _, _ = counts(open(keep).read())
    skip, stops, done, end = [], [], {}, None
    last = time.time() + a.seconds
    while True:
        text = run([a.kernel, a.image, "run", driver, "--limit", str(a.limit)], path, skip, max(1, last - time.time()), os.path.dirname(path))
        done, begun, end = counts(text)
        if end:
            break
        m = re.search(r"^kernel: (.*)$", text, re.M)
        stops.append((begun, m[1] if m else text.strip().splitlines()[-1] if text.strip() else "no output"))
        if len(skip) == a.skips or begun in skip or begun == 0 or time.time() > last - 5:
            break
        skip.append(begun)
    same = sum(1 for n, r in done.items() if native.get(n) == r)
    other = [(n, r, native.get(n)) for n, r in sorted(done.items()) if native.get(n) != r]
    passed = sum(r[0] for r in done.values())
    return dict(name=name, passed=passed, native=sum(r[0] for r in native.values()), statements=len(native), same=same, other=other,
                stops=stops, whole=bool(end) and not stops and same == len(native))


def main():
    p = argparse.ArgumentParser()
    for x in ("kernel", "image", "julia", "native"):
        p.add_argument(x, type=os.path.abspath)
    p.add_argument("--jobs", type=int, default=8)
    p.add_argument("--seconds", type=int, default=60)
    p.add_argument("--skips", type=int, default=3)
    p.add_argument("--limit", type=int, default=100_000_000_000)
    p.add_argument("files", nargs="+", type=os.path.abspath)
    a = p.parse_args()
    os.makedirs(a.native, exist_ok=True)
    results = []
    with ThreadPoolExecutor(a.jobs) as pool:
        for done in as_completed([pool.submit(one, f, a) for f in a.files]):
            r = done.result()
            results.append(r)
            print(f"{r['name']:<18} passed {r['passed']:>7} of {r['native']:>8}; statements the same {r['same']:>4} of {r['statements']:>4}"
                  + ("  WHOLE" if r["whole"] else ""), flush=True)
            for n, got, want in r["other"][:4]:
                print(f"      statement {n}: {got}, rc1 {want}", flush=True)
            for n, why in r["stops"]:
                print(f"      stopped in {n}: {why[:200]}", flush=True)
    print(sum(r["whole"] for r in results), "of", len(results), "files whole;", sum(len(r["other"]) for r in results), "statements differ;",
          sum(r["passed"] for r in results), "tests passed")


main()
