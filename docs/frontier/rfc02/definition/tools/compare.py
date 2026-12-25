#!/usr/bin/env python3
"""Runs many small programs on the definition, in the checker, and compares how each ends with rc1.

    tools/compare.py PROGRAMS.jl WORKDIR [PART]     PROGRAMS.jl has functions `t001()`, `t002()`, ..., and whatever they need

The programs are split into parts of 20, which are exported and run side by side, 6 at a time (NPROC). PART picks one of them, from 1.
The definition is the one around this file, or the folder that DEFINITION names, such as a commit written out with `git archive`.
Needs Julia 1.14.0-rc1 (JULIA) and AnTT (as check.sh finds it). Prints each program that ends otherwise than in rc1, and a count.
"""
import hashlib, json, os, pathlib, re, subprocess, sys
from concurrent.futures import ThreadPoolExecutor, as_completed

HERE = pathlib.Path(__file__).resolve().parent
D = HERE.parent
SRC = pathlib.Path(os.environ.get("DEFINITION", D)) / "src"
JULIA = os.environ.get("JULIA", os.path.expanduser("~/.local/opt/julia-1.14.0-rc1/bin/julia"))
NPROC, SIZE, TERM = int(os.environ.get("NPROC", 6)), 20, 1
MOVES, LIMIT = int(os.environ.get("MOVES", 20000)), int(os.environ.get("LIMIT", 40))       # of one program: moves, and seconds
source, work = pathlib.Path(sys.argv[1]), pathlib.Path(sys.argv[2]).resolve()
only = int(sys.argv[3]) if len(sys.argv) > 3 else None

def run(cmd, cwd, limit, out=None):
    try:
        r = subprocess.run(["nice", "-n", "19"] + cmd, cwd=cwd, stdin=subprocess.DEVNULL, capture_output=True, text=True, timeout=limit, env=ENV)
        return r.returncode, r.stdout, r.stderr
    except subprocess.TimeoutExpired:
        return -1, "", "no answer in %d s" % limit

# ---- the parts: what isn't a program goes into each
chunks = re.split(r"(?m)^(?=(?:function )?t\d+\()", source.read_text())
def split_tail(c):       # lines after a one-line program, up to the next, belong to all parts
    lines = c.split("\n")
    if lines[0].startswith("function"):
        k = lines.index("end") + 1 if "end" in lines else 1
    else:
        k = 1
    return "\n".join(lines[:k]), "\n".join(lines[k:])
head, programs, extra = chunks[0], [], []
for c in chunks[1:]:
    a, b = split_tail(c)
    programs.append(a); extra.append(b)
common = head + "\n".join(extra)
stem = "".join(w.capitalize() for w in source.stem.split("_"))
parts = [(i // SIZE + 1, programs[i:i + SIZE]) for i in range(0, len(programs), SIZE)]
if only: parts = [p for p in parts if p[0] == only]

project = work / "project"
(project / "src").mkdir(parents=True, exist_ok=True)
subprocess.run([str(D / "check.sh"), "check", "src/Lists.antt"], stdin=subprocess.DEVNULL, capture_output=True)     # writes antt-project.json
config = json.loads((D / "antt-project.json").read_text())
# a copy of the definition, so that it may be edited while this runs
copy = work / "definition" / "src"
copy.mkdir(parents=True, exist_ok=True)
modules = [l for l in (SRC / "Lib.antt").read_text().splitlines() if not re.search(r"Image$|mod Examples$|mod Table$", l)]
(copy / "Lib.antt").write_text("\n".join(modules) + "\n")
for l in modules:
    if l.startswith("pub mod "): (copy / f"{l.split()[2]}.antt").write_text((SRC / f"{l.split()[2]}.antt").read_text())
(copy.parent / "antt-project.json").write_text(json.dumps(config))
config["name"] = "many"; config["mounts"]["julia"] = str(copy.parent)
(project / "antt-project.json").write_text(json.dumps(config))
ENV = dict(os.environ, ANTT_CACHE_DIR=str(work / "cache"))
ANTT = os.environ.get("ANTT", os.path.expanduser("~/.local/share/rattle-toolchains/3237c149/antt"))

EXPORTER = "".join((D / f).read_text() for f in ("tools/export.jl", "tools/toy.jl", "tools/known.txt", "prelude/Prelude.jl"))
RUNNER = '''from Prim.Native.Nat use ℕ, suc
from std.Bool use Bool, cond, false
from std.List use List, [], ◌∷◌
from std.Option use Option, some
from julia.State use Ending, Ty, Val, ref, returned, struct, uncaught
from julia.Types use same_ty, same_val
from julia.Lists use from, upto
from julia.Choice use ours
from julia.Run use booted, quietly
from many.%(name)sImage use calls, image, throws

abbrev pub ending : Val → Option Ending
ending f = (quietly ours %(moves)d (booted image f [])).over

abbrev right : Option Ending → Val → Bool
right (some (returned a)) v = same_val a v
right _ v = false

abbrev thrown : Option Ending → Ty → Bool
thrown (some (uncaught (struct t _))) u = same_ty t u
thrown (some (uncaught (ref t _))) u = same_ty t u
thrown _ u = false

abbrev wrong : ℕ → List (Val × Val) → List (ℕ × Option Ending)
wrong n [] = []
wrong n ((f, v) ∷ l) = let e = ending f in cond (right e v) (wrong (suc n) l) ((n, e) ∷ wrong (suc n) l)

abbrev wrong_throws : ℕ → List (Val × Ty) → List (ℕ × Option Ending)
wrong_throws n [] = []
wrong_throws n ((f, v) ∷ l) = let e = ending f in cond (thrown e v) (wrong_throws (suc n) l) ((n, e) ∷ wrong_throws (suc n) l)
'''

def readable(t):         # lists of byte numbers as text, the rest on one line
    t = re.sub(r"\s+", " ", t)
    def text(m):
        ns = [int(x) for x in re.findall(r"\d+", m.group(0))]
        return '"' + bytes(n % 256 for n in ns).decode("utf8", "replace") + '"' if ns and all(9 <= n < 256 for n in ns) else m.group(0)
    return re.sub(r"\((?:\d+ ∷ )+\[\]\)", text, t)

def listed(s, part):     # the notes of a list in the image: number -> program
    i = s.index("abbrev pub %s :" % part); t = s[i:]; j = t.find("\n]"); t = t[:j if j >= 0 else 0]
    return len(re.findall(r"\n  \(", t)), dict((int(a), b) for a, b in re.findall(r"--  ?(\d+) (t\d+.*)", t))

def one_part(p):
    n, progs = p
    name = f"{stem}{n}"
    text = common + "\n" + "\n".join(progs) + "\n"
    key = hashlib.sha1((text + EXPORTER).encode()).hexdigest()
    (work / f"{name}.jl").write_text(text)
    kept, log = work / f"{name}.key", work / f"{name}.log"
    if kept.exists() and kept.read_text() == key:
        code, out, err = 0, log.read_text(), ""
    else: code, out, err = run([JULIA, "-O1", "--startup-file=no", "--threads=1,0", str(HERE / "export.jl"), "--batch", str(work / f"{name}.jl"), str(project / "src")], work, 100)
    (work / f"{name}.log").write_text(out + err)
    image = project / "src" / f"{name}Image.antt"
    if code == 0 and image.exists(): kept.write_text(key)
    if code != 0 or not image.exists(): return name, 0, 0, len(progs), [f"{name}: not exported ({err.strip().splitlines()[0][:200] if err.strip() else code})"], []
    left = [l.strip() for l in out.splitlines() if re.match(r"\s+t\d+", l)]
    s = image.read_text(); runner = RUNNER % dict(name=name, moves=MOVES); terms = []
    notes = {}
    for part, f in (("calls", "wrong"), ("throws", "wrong_throws")):
        k, notes[part] = listed(s, part)
        for i in range(0, k, TERM):
            terms.append(f"{part}_{i}"); runner += f"\nabbrev pub {part}_{i} : List (ℕ × Option Ending)\n{part}_{i} = {f} {i} (upto {TERM} (from {i} {part}))\n"
    (project / "src" / f"Run{name}.antt").write_text(runner)
    return name, sum(listed(s, x)[0] for x in ("calls", "throws")), terms, len(progs), left, notes

total = bad = 0
with ThreadPoolExecutor(NPROC) as pool:
    results = list(pool.map(one_part, parts))
    (project / "src" / "Lib.antt").write_text("".join(f"pub mod {r[0]}Image\npub mod Run{r[0]}\n" for r in results if r[2]))
    for r, (code, out, err) in zip(results, pool.map(lambda r: run([ANTT, "check", f"src/Run{r[0]}.antt"], project, 100) if r[2] else (0, "", ""), results)):
        if code != 0: sys.exit(f"{r[0]} doesn't check, so nothing was run:\n" + "\n".join((out + err).splitlines()[:8])[:1500])
    for r in results: total += r[1]
    print(f"{total} programs to run", flush=True)
    done = 0
    waiting = {pool.submit(run, [ANTT, "nf", "--whole", "--step-limit", "2000000000", f"src/Run{r[0]}.antt", t], project, LIMIT): (r, t) for r in results if r[2] for t in r[2]}
    for w in as_completed(waiting):
        (r, t), (code, out, err) = waiting[w], w.result()
        part, first = t.split("_"); done += 1
        if done % 25 == 0: print(f"... {done} done, {bad} otherwise", flush=True)
        notes = r[5][part]
        if not out.strip():
            for k in range(int(first), int(first) + TERM):
                if k in notes: bad += 1; print(f"{r[0]} {notes[k][:100]}\n      no answer: {err.strip()[-160:]}", flush=True)
            continue
        for m in re.finditer(r"\((\d+), (some \(|none)((?:(?!\(\d+, (?:some|none)).)*)", readable(out).replace("julia.State.", "")):
            bad += 1; print(f"{r[0]} {notes.get(int(m.group(1)), t)[:110]}\n      {(m.group(2) + m.group(3))[:330]}", flush=True)
for r in results:
    for l in r[4]: print("left out:", l[:200])
print(f"{total} programs ran, {total - bad} end as in rc1, {bad} otherwise; {sum(r[3] for r in results) - total} left out")
