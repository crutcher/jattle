"""Summarise red.<label>.txt files written by run_reductions.sh. Usage: analyse_reductions.py OUTDIR."""
import sys, glob, os, collections
d = sys.argv[1]
modes = {}
for f in sorted(glob.glob(os.path.join(d, "red.*.txt"))):
    label = os.path.basename(f)[4:-4]
    rows = {}
    for line in open(f):
        parts = line.split()
        key = " ".join(parts[:-1]); rows[key] = parts[-1]   # bits compared as strings
    modes[label] = rows
order = ["default", "default2", "haswell", "O1", "O0", "min", "x86-64", "x86-64-min"]
order = [m for m in order if m in modes]
ops = ["sum", "usersimd", "sum(abs2)", "mr(abs2,+)", "prod(1+x/n)", "mapreduce", "maximum", "minimum"]
model_of = {"sum": "model", "usersimd": "foldl", "sum(abs2)": "model(abs2)", "mr(abs2,+)": "model(mr)", "prod(1+x/n)": "model(prod)", "mapreduce": None}
cases = sorted({k.rsplit(" ", 1)[0] for k in modes["default"]}, key=lambda s: (s.split()[0], s.split()[1], int(s.split()[2][2:])))
print("Cells: how many of the %d cases (type x data x length) give the same bits as..." % len(cases))
print("%-12s %s" % ("op", " ".join("%-11s" % m for m in order)))
for op in ops:
    for ref in (["default"] + (["model"] if model_of.get(op) else [])):
        cells = []
        for m in order:
            same = 0
            for c in cases:
                a = modes[m][c + " " + op]
                b = modes["default"][c + " " + op] if ref == "default" else modes[m][c + " " + model_of[op]]
                same += a == b
            cells.append("%3d/%-7d" % (same, len(cases)))
        print("%-12s %s   (vs %s)" % (op, " ".join("%-11s" % x for x in cells), ref if ref == "default" else "sequential model"))
# models are mode-independent?
for mdl in ("model", "foldl", "model(abs2)", "model(mr)", "model(prod)"):
    vals = {m: tuple(modes[m][c + " " + mdl] for c in cases) for m in order}
    print(mdl, "identical in every mode:", len(set(vals.values())) == 1)
# cases where min disagrees with the sequential model for sum
for m in ("min", "O0", "x86-64-min"):
    bad = [c for c in cases if modes[m][c + " sum"] != modes[m][c + " model"]]
    print(m, "sum != sequential model in:", bad)
