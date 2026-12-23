"""Compare two libm sweep files (lines `function input-bits result-bits`, as probes/fidelity/libm*.jl
print them). Bits are compared as integers parsed from the decimal strings, never as floats.
Usage: compare_sweeps.py A B [--diffs OUT]. Prints per-function counts and the ulp distance histogram."""
import sys, collections
a, b = sys.argv[1], sys.argv[2]
out = open(sys.argv[4], "w") if len(sys.argv) > 4 and sys.argv[3] == "--diffs" else None
def ordered(u):  # map float64 bits to a monotone integer line, so ulp distance is a difference
    return u if u < (1 << 63) else (1 << 63) - u
total = collections.Counter(); diff = collections.Counter(); ulps = collections.Counter()
inputs_differ = 0
with open(a) as fa, open(b) as fb:
    for la, lb in zip(fa, fb):
        na, xa, ra = la.split(); nb, xb, rb = lb.split()
        assert na == nb
        if xa != xb: inputs_differ += 1; continue
        total[na] += 1
        if ra != rb:
            diff[na] += 1
            ulps[abs(ordered(int(ra)) - ordered(int(rb)))] += 1
            if out: out.write(f"{na} {xa} {ra} {rb}\n")
print("inputs differing:", inputs_differ)
print("results differing: %d of %d" % (sum(diff.values()), sum(total.values())))
for k, v in sorted(diff.items(), key=lambda kv: -kv[1]): print("  %-6s %6d of %d" % (k, v, total[k]))
print("ulp distances:", dict(sorted(ulps.items())))
