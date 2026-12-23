#!/usr/bin/env python3
"""Follow-up item 5: how many IR statements `verne` spends on one interpreted `pow_body` call, and how
long 10^4 calls take.

    python3 -I pow_verne.py VERNE [N ...]

VERNE is the built `//crates/verne/cli/verne`. Verne charges fuel per frame: a callee starts with the
caller's whole fuel (crates/verne/eval/src/eval_ir.rt:541-558), so the frame that runs out counts only
its own statements. So, for each exponent N (default 1234 and 24575), it finds by bisection the largest
k for which `println(inline_calls(k, x, N))` runs within the CLI's fuel (`FUEL`,
crates/verne/cli/src/lib.rt:36): `pow_body` with its helpers written in, k times in one frame. Less the
same for `inline_empty`, the loop alone, that is statements per call. It also bisects `calls`, which
calls `pow_body` itself, for what a call costs its caller. Then it times 10^4 calls of `pow_body`, as 100
top-level statements of 100 calls each, against the same program with no calls: CPU seconds of the
`verne` process (user + system), median of 3 interleaved runs.
"""
import os, resource, subprocess, sys, tempfile, time

FUEL = 1000000
HERE = os.path.dirname(os.path.abspath(__file__))
BODY = open(os.path.join(HERE, "pow_verne.jl")).read()
X = "1.0000001"


def run(verne, tail):
    with tempfile.NamedTemporaryFile("w", suffix=".jl", delete=False) as f:
        f.write(BODY + "\n" + tail)
        path = f.name
    r0 = resource.getrusage(resource.RUSAGE_CHILDREN)
    p = subprocess.run([verne, path], capture_output=True, text=True)
    r1 = resource.getrusage(resource.RUSAGE_CHILDREN)
    dt = (r1.ru_utime - r0.ru_utime) + (r1.ru_stime - r0.ru_stime)
    os.unlink(path)
    return p.stdout + p.stderr, dt


def fits(verne, fn, k, n):
    out, _ = run(verne, "println(%s(%d, %s, %d))\n" % (fn, k, X, n))
    if "out of fuel" in out:
        return False
    if "ERROR" in out or "not supported" in out:
        sys.exit("verne can't run it:\n" + out)
    return True


def largest(verne, fn, n):
    lo, hi = 1, 2
    while fits(verne, fn, hi, n):
        lo, hi = hi, hi * 2
    while hi - lo > 1:
        mid = (lo + hi) // 2
        if fits(verne, fn, mid, n):
            lo = mid
        else:
            hi = mid
    return lo


def main(verne, ns):
    print("load average at start: %s" % open("/proc/loadavg").read().split()[0])
    for n in ns:
        k = largest(verne, "inline_calls", n)
        k0 = largest(verne, "inline_empty", n)
        per = FUEL / k - FUEL / k0
        print("n=%d: inline_calls fits up to k=%d (%.1f statements each, loop included); inline_empty up to "
              "k=%d (%.1f each); so %.0f statements per pow_body, in one frame" % (n, k, FUEL / k, k0, FUEL / k0, per))
        kc = largest(verne, "calls", n)
        k1 = largest(verne, "empty_calls", n)
        print("n=%d: calls fits up to k=%d, empty_calls up to k=%d: a call costs its caller %.0f statements"
              % (n, kc, k1, FUEL / kc - FUEL / k1))
        body = "".join("println(calls(100, %s, %d))\n" % (X, n) for _ in range(100))
        none = "".join("println(empty_calls(100, %s, %d))\n" % (X, n) for _ in range(100))
        ts, t0 = [], []
        for _ in range(3):
            ts.append(run(verne, body)[1])
            t0.append(run(verne, none)[1])
        ts.sort()
        t0.sort()
        dt = ts[1] - t0[1]
        print("n=%d: 10^4 calls in %.3f CPU s (median of 3: %.3f s, less %.3f s without the calls; runs %s); "
              "so %.1f s per 10^6 calls, %.1f million statements a second"
              % (n, dt, ts[1], t0[1], " ".join("%.3f" % t for t in ts), dt * 100, per * 1e4 / dt / 1e6))
    print("load average at end: %s" % open("/proc/loadavg").read().split()[0])


if __name__ == "__main__":
    main(sys.argv[1], [int(a) for a in sys.argv[2:]] or [1234, 24575])
