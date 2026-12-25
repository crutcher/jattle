#!/usr/bin/env python3
"""Runs the conformance programs on the kernel, and compares each with rc1's own `include` by the toy's rules:
standard output, and the first line of the exception that ended the program.

    python3 check.py KERNEL IMAGE JULIA [--jobs N] [--limit STEPS] [--only TEXT] [--ours | --mixed] [--table FILE] [--native FOLDER] [--asks FOLDER] FILE_OR_FOLDER...

rc1 runs at -O1, once for each content of a program, and what it did is kept in the folder that --native names. A program that the
kernel stopped counts as wrong if what it had printed by then isn't how rc1's output begins.
--ours: the programs are lowered by Verne's own front end (`crates/verne/lower`), not by Julia's. --mixed: so too, but a
statement that it refuses goes to Julia's, by itself. --table keeps one line for each program:
its name, what came of it, how it ended, and how many statements each lowerer lowered (and how many of Julia's
were refused by ours), and `nameless` if a keyword call lost its names on the way. --asks: a file of counts for each program, for asks.py.
"""
import argparse, collections, concurrent.futures, hashlib, json, pathlib, re, subprocess, sys, tempfile

HERE = pathlib.Path(__file__).resolve().parent
parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
for name in ("kernel", "image", "julia"):
    parser.add_argument(name)
parser.add_argument("--jobs", type=int, default=6)
parser.add_argument("--timeout", type=int, default=600)
parser.add_argument("--limit", type=int, default=2_000_000_000)
parser.add_argument("--only", default="")
parser.add_argument("--ours", action="store_true")
parser.add_argument("--mixed", action="store_true")
parser.add_argument("--table", type=pathlib.Path)
parser.add_argument("--native", type=pathlib.Path, required=True)
parser.add_argument("--asks", type=pathlib.Path)
parser.add_argument("programs", nargs="+", type=pathlib.Path)
o = parser.parse_args()
programs = []
for path in o.programs:
    programs += sorted(path.glob("*.jl")) if path.is_dir() else [path]
programs = [p.resolve() for p in programs if o.only in str(p)]
o.native.mkdir(parents=True, exist_ok=True)
if o.asks:
    o.asks.mkdir(parents=True, exist_ok=True)


def first_line(path):
    lines = path.read_text(errors="replace").splitlines() if path.exists() else []
    return lines[0] if lines else "the process died"


def native(p):
    # the path is part of what a program can print
    key = hashlib.sha256(b"\0".join([p.read_bytes(), str(p).encode(), (HERE / "native.jl").read_bytes(), o.julia.encode()])).hexdigest()[:16]
    out = o.native / f"{p.parent.name}-{p.stem}-{key}"
    if not out.exists():
        with open(f"{out}.stdout", "wb") as stdout:
            subprocess.run(["nice", "-n", "19", o.julia, "-O1", "--startup-file=no", str(HERE / "native.jl"), str(p), str(out)],
                           stdout=stdout, stderr=subprocess.DEVNULL, timeout=o.timeout)
    return first_line(out), pathlib.Path(f"{out}.stdout").read_bytes()


def ours(p, folder):
    out = folder / f"{p.parent.name}-{p.stem}"
    program = p
    if o.mixed:
        # the call that reads the program goes through Julia's lowerer
        program = pathlib.Path(f"{out}.mixed.jl")
        name = json.dumps(str(p)).replace("$", "\\$")
        program.write_text(f"ccall(:verne_include, Any, (Any, Any, Any), Main, read({name}, String), {name})\n")
    with open(f"{out}.stdout", "wb") as stdout, open(f"{out}.stderr", "wb") as stderr:
        try:
            r = subprocess.run(["nice", "-n", "19", o.kernel, o.image, "run", str(program), "--out", str(out), "--limit", str(o.limit), "--stats"] + ["--ours"] * o.ours + ["--mixed"] * o.mixed
                               + (["--asks", str(o.asks / f"{p.parent.name}-{p.stem}.tsv")] if o.asks else []),
                               stdout=stdout, stderr=stderr, timeout=o.timeout)
        except subprocess.TimeoutExpired:
            return "kernel: timeout", b"", ""
    err = pathlib.Path(f"{out}.stderr").read_text(errors="replace")
    ending = first_line(out)
    if not out.exists():
        fault = [l for l in err.splitlines() if l and not l.startswith("kernel: a fault: panicked at")]
        ending = "kernel: a fault: " + (fault[0] if fault else str(r.returncode))
    return ending, pathlib.Path(f"{out}.stdout").read_bytes(), err


with tempfile.TemporaryDirectory() as t:
    t = pathlib.Path(t)
    with concurrent.futures.ThreadPoolExecutor(o.jobs) as pool:
        results = list(pool.map(lambda p: (p, native(p), ours(p, t)), programs))
same, stopped, wrong, steps, reasons, table = 0, 0, 0, [], collections.defaultdict(list), []
for p, (want, printed), (got, ours_printed, err) in results:
    name = f"{p.parent.name}/{p.stem}"
    m = re.search(r"; (\d+) steps", err)
    if m:
        steps.append(int(m.group(1)))
    how = "same" if (want, printed) == (got, ours_printed) else "stopped" if got.startswith("kernel: ") and printed.startswith(ours_printed) else "wrong"
    by = re.search(r"(\d+) statements lowered by our front end, (\d+) by Julia's lowerer(?:, (\d+))?", err)
    table.append("\t".join([name, how, got, by.group(1) if by else "?", by.group(2) if by else "?", (by.group(3) or "0") if by else "?", "nameless" if "our front end: a keyword call without its names" in err else "", str(len(ours_printed))]))
    if how == "same":
        same += 1
    elif how == "stopped":
        stopped += 1
        reasons[got].append(name)
    else:
        wrong += 1
        print(f"WRONG  {name}: ended {got[:160]!r}, rc1 {want[:160]!r}")
        a, b = printed.splitlines(), ours_printed.splitlines()
        for i in range(max(len(a), len(b))):
            x, y = (a[i] if i < len(a) else None), (b[i] if i < len(b) else None)
            if x != y:
                print(f"    line {i + 1}: rc1 {x!r:.150}\n    line {i + 1}: we  {y!r:.150}")
                break
for reason, names in sorted(reasons.items(), key=lambda r: -len(r[1])):
    print(f"{len(names):4} stopped: {reason[8:200]}\n        {' '.join(names[:8])}")
if o.table:
    o.table.write_text("\n".join(table) + "\n")
steps.sort()
print(f"{same} of {len(programs)} the same, {wrong} wrong, {stopped} stopped"
      + (f"; steps: median {steps[len(steps) // 2]:,}, most {steps[-1]:,}" if steps else ""))
sys.exit(0 if same == len(programs) else 1)
