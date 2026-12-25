#!/usr/bin/env python3
"""Runs many small programs on the definition, in the checker, and compares how each ends, and what it writes, with rc1.

    tools/compare.py PROGRAMS.jl WORKDIR [PART|t012]     PROGRAMS.jl has functions `t001()`, `t002()`, ..., and whatever they need;
                                                    a program that leaves with `exit(n)` is called `x001()` and so on

The programs are split into parts of 20, which are exported and run side by side, 6 at a time (NPROC). PART picks one of them, from 1;
`t012` picks that program alone.
The definition is the one around this file, or the folder that DEFINITION names, such as a commit written out with `git archive`.
Needs Julia 1.14.0-rc1 (JULIA) and AnTT (as check.sh finds it).

**A program counts as right only if the checker prints a 1 for it.** Everything else is named: it ends otherwise, it writes otherwise, it stops and says
why, it isn't over after so many moves (MOVES), the checker gave no answer in time (LIMIT, in seconds), or
it ran out of memory (ROOM, such as 20GiB; the checker's own limit is 8GiB). A run of 100,000 moves takes some 5 GB and 3 minutes, and one of 400,000
takes 20 GB and 6 to 9 minutes on an idle machine. PATIENCE is how many steps a program may take in rc1, a million if nothing is said.
"""
import hashlib, json, os, pathlib, re, subprocess, sys
from concurrent.futures import ThreadPoolExecutor, as_completed

HERE = pathlib.Path(__file__).resolve().parent
D = HERE.parent
SRC = pathlib.Path(os.environ.get("DEFINITION", D)) / "src"
JULIA = os.environ.get("JULIA", os.path.expanduser("~/.local/opt/julia-1.14.0-rc1/bin/julia"))
NPROC, SIZE = int(os.environ.get("NPROC", 6)), 20
MOVES, LIMIT = int(os.environ.get("MOVES", 1000000)), int(os.environ.get("LIMIT", 100))       # of one program: moves, and seconds
source, work = pathlib.Path(sys.argv[1]), pathlib.Path(sys.argv[2]).resolve()
only = sys.argv[3] if len(sys.argv) > 3 else None
ROOM = ["--memory-limit", os.environ["ROOM"]] if "ROOM" in os.environ else []

def run(cmd, cwd, limit, out=None):
    try:
        r = subprocess.run(["nice", "-n", "19"] + cmd, cwd=cwd, stdin=subprocess.DEVNULL, capture_output=True, text=True, timeout=limit, env=ENV)
        return r.returncode, r.stdout, r.stderr
    except subprocess.TimeoutExpired:
        return -1, "", "no answer in %d s" % limit

# ---- the parts: what isn't a program goes into each
chunks = re.split(r"(?m)^(?=(?:function )?[tx]\d+\(\))", source.read_text())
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
    if not only or only.isdigit() or re.match(r"(?:function )?%s\(\)" % re.escape(only), a): programs.append(a)
    extra.append(b)
common = head + "\n".join(extra)
stem = "".join(w.capitalize() for w in source.stem.split("_"))
parts = [(i // SIZE + 1, programs[i:i + SIZE]) for i in range(0, len(programs), SIZE)]
if only and only.isdigit(): parts = [p for p in parts if p[0] == int(only)]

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
RUNNER = '''from Prim.Native.Nat use ℕ, suc, zero, ◌%%◌, ◌*◌
from native.Bool use eqb, leb
from std.Bool use Bool, cond, false, true, ◌&&◌, ◌||◌
from std.List use List, [], ◌∷◌
from std.Option use Option, none, some
from julia.State use
    Cell, Datum, Ending, Request, State, Text, Ty, Val, Vals, answers, bytes, clock, empty, entropy, event, every, exits, gap, more, named, number, only, quiet, read,
    ref, returned, struct, system, type, typ, uncaught, write
from julia.Known use String
from julia.Types use alike, given, same_ty, same_val
from julia.Lists use all_of, join, len, nth, same
from julia.Maps use get, same_ref
from julia.Choice use ours
from julia.Rows use Choice, Judge, nobody, unsettled
from julia.Run use booted
from julia.Step use move
from julia.Meaning use view
from julia.Driven use asked
from many.%(name)sImage use calls, image, leavers, throws, without_method

-- ---- The judge: ours. But where it finds no method, the image may only lack it. There is none if rc1 has said so, or if the image has one that is
-- younger than the world that was asked about, for it has all that match.

abbrev same_all : List Ty → List Val → Bool
same_all [] [] = true
same_all (t ∷ ts) (typ u ∷ us) = same_ty t u && same_all ts us
same_all _ _ = false

abbrev among : List Ty → List Ty → Bool
among ts [] = false
among ts (named n us ∷ l) = same_all ts (given us) || among ts l
among ts (_ ∷ l) = among ts l

-- something of a type that the program has made while it ran, or that type itself: all its methods are here
abbrev is_made : Ty → Bool
is_made (every v t) = is_made t
is_made (named n ps) = leb (len image.defs.types) n
is_made t = false

abbrev made_here : List Ty → Bool
made_here (type (typ t) ∷ ts) = is_made t
made_here (only (typ t) ∷ ts) = is_made t
made_here (t ∷ ts) = is_made t
made_here [] = false

abbrev found : Choice → Bool
found nobody = false
found (unsettled why) = false
found c = true

abbrev careful : Judge
careful = record ours { choose = λ D w ts. elim (ours.choose D w ts) [
    nobody ↦ cond (among ts without_method || made_here ts || leb (suc w) (len D.events) && found (ours.choose D (len D.events) ts)) nobody (unsettled MISSING)
  | c ↦ c
  ] }
  where
    MISSING : Text
    MISSING = %(missing)s

-- ---- The host: it takes what is written, has nothing to read, a clock that goes on by a second each time, and no other news.

abbrev host : ℕ → Request → Datum
host k (write fd bs) = number (len bs)
host k (read fd n) = bytes []
host k clock = number (1000000000 * suc k)
host k (entropy n) = bytes (all_of n 7)
host k event = number 0
host k (system x ds) = number (cond (same x %(time)s) %(now)d 0)

-- Moves of the one thread, till it's over: how many were left, how often it asked, what it wrote to the streams 1 and 2, the last word first, and the state
abbrev play : ℕ → ℕ → List Text → List Text → State → ℕ × List Text × List Text × State
play zero k out err s = (0, out, err, s)
play (suc n) k out err s = elim s.over [
    some e ↦ (suc n, out, err, s)
  | none ↦ elim (asked (view s)) [
      some q ↦ let after = move careful 0 (answers (host k q)) s in elim q [
        write fd bs ↦ cond (leb fd 1) (play n (suc k) (bs ∷ out) err after) (play n (suc k) out (bs ∷ err) after)
      | _ ↦ play n (suc k) out err after
      ]
    | none ↦ play n k out err (move careful 0 quiet s)
    ]
  ]

abbrev all_said : List Text → Text → Text
all_said [] x = x
all_said (y ∷ ys) x = all_said ys (join y x)

-- ---- Is it what rc1 says? Strings are compared by their letters, and an expected gap is what can't be compared.

abbrev letters : List Cell → List Cell → Bool
letters [] [] = true
letters (some v ∷ a) (some w ∷ b) = same_val v w && letters a b
letters _ _ = false

abbrev same_string : State → Val → Val → Bool
same_string s (ref t r) (ref u q) = same_ty t u && (same_ref r q || (alike String t && elim (get r s.heap) [
    some a ↦ elim (get q s.heap) [ some b ↦ letters a.cells b.cells | none ↦ false ]
  | none ↦ false
  ]))
same_string s v w = same_val v w

abbrev mutual
  as_expected : State → Val → Val → Bool
  as_expected s (struct t vs) (struct u ws) = same_ty t u && all_expected s vs ws
  as_expected s v w = same_string s v w

  all_expected : State → Vals → Vals → Bool
  all_expected s (more v vs) (more w ws) = as_expected s v w && all_expected s vs ws
  all_expected s (more v vs) (gap ws) = all_expected s vs ws
  all_expected s (gap vs) (gap ws) = all_expected s vs ws
  all_expected s empty empty = true
  all_expected s vs ws = false

abbrev from_cells : List Cell → Vals
from_cells [] = empty
from_cells (some v ∷ cs) = more v (from_cells cs)
from_cells (none ∷ cs) = gap (from_cells cs)

abbrev right : State → Ending → Val → Bool
right s (returned v) w = as_expected s v w
right s _ w = false

abbrev thrown : State → Ending → Val → Bool
thrown s (uncaught (ref t r)) (struct u ws) = same_ty t u && elim (get r s.heap) [ some o ↦ all_expected s (from_cells o.cells) ws | none ↦ false ]
thrown s (uncaught v) w = as_expected s v w
thrown s _ w = false

-- 1 as in rc1, 2 it ends otherwise, 3 it isn't over, 4 it writes otherwise, 0 there's no such program; how many moves were left; the ending; what it wrote
abbrev Report : Type 0
Report = ℕ × ℕ × Option Ending × Text × Text

abbrev left : State → Ending → ℕ → Bool
left s (exits n) m = eqb (n %% 256) m  -- the system keeps no more of it
left s _ m = false

abbrev report : {A : Type 0} → (State → Ending → A → Bool) → Option (Val × A × List ℕ × List ℕ) → Report
report is none = (0, 0, none, [], [])
report is (some (f, v, out, err)) = told (play %(moves)d 0 [] [] (booted image f []))
  where
    told : ℕ × List Text × List Text × State → Report
    told (n, o, e, s) = elim s.over [
        none ↦ (3, n, none, all_said o [], all_said e [])
      | some x ↦ cond (is s x v)
          (cond (same (all_said o []) out && same (all_said e []) err) (1, n, none, [], []) (4, n, some x, all_said o [], all_said e []))
          (2, n, some x, all_said o [], all_said e [])
      ]
'''

def readable(t):         # lists of byte numbers as text, the rest on one line
    t = re.sub(r"\s+", " ", t)
    def text(m):
        ns = [int(x) for x in re.findall(r"\d+", m.group(0))]
        return '"' + bytes(n % 256 for n in ns).decode("utf8", "replace") + '"' if ns and all(9 <= n < 256 for n in ns) else m.group(0)
    return re.sub(r"\((?:\d+ ∷ )+\[\]\)", text, t)

def listed(s, part):     # the notes of a list in the image: number -> program
    i = s.index("\n%s = [" % part); t = s[i:]; t = t[:t.index("\n]")] if not t.startswith("\n%s = []" % part) else ""
    return len(re.findall(r"\n  \(", t)), dict((int(a), b) for a, b in re.findall(r"--  ?(\d+) ([tx]\d+.*)", t))

def one_part(p):
    n, progs = p
    name = f"{stem}{n}"
    text = common + "\n" + "\n".join(progs) + "\n"
    key = hashlib.sha1((text + EXPORTER).encode()).hexdigest()
    (work / f"{name}.jl").write_text(text)
    kept, log = work / f"{name}.key", work / f"{name}.log"
    if kept.exists() and kept.read_text() == key:
        code, out, err = 0, log.read_text(), ""
    else: code, out, err = run([JULIA, "-O1", "--startup-file=no", "--threads=1,0", str(HERE / "export.jl"), "--batch", str(work / f"{name}.jl"), str(project / "src")], work, 400)
    (work / f"{name}.log").write_text(out + err)
    image = project / "src" / f"{name}Image.antt"
    if code == 0 and image.exists(): kept.write_text(key)
    if code != 0 or not image.exists(): return name, 0, 0, len(progs), [f"{name}: not exported ({err.strip().splitlines()[0][:200] if err.strip() else code})"], []
    left = [l.strip() for l in out.splitlines() if re.match(r"\s+[tx]\d+", l)]
    as_term = lambda t: "(" + " ∷ ".join(map(str, t.encode())) + " ∷ [])"
    now = int.from_bytes(__import__("struct").pack(">d", 1.8e9), "big")
    s = image.read_text(); terms = []
    runner = RUNNER % dict(name=name, moves=MOVES, now=now, time=as_term("time"), missing=as_term("this image has no method for the call, and rc1 may have one"))
    notes = {}
    for part, f in (("calls", "right"), ("throws", "thrown"), ("leavers", "left")):
        k, notes[part] = listed(s, part)
        for i in range(k):
            terms.append(f"{part}_{i}"); runner += f"\nabbrev pub {part}_{i} : Report\n{part}_{i} = report {f} (nth {part} {i})\n"
    (project / "src" / f"Run{name}.antt").write_text(runner)
    return name, sum(listed(s, x)[0] for x in ("calls", "throws", "leavers")), terms, len(progs), left, notes

KINDS = {"as in rc1": 0, "end otherwise": 0, "write otherwise": 0, "stop and say why": 0, "aren't over after the moves": 0, "no answer in time": 0, "out of memory": 0}
def judge(out):          # what the checker printed for one program: its kind, and what to show
    m = re.match(r"\s*\((\d+), (\d+), (.*)\)\s*$", re.sub(r"\b(?:julia\.State|std\.Option|std\.List)\.", "", readable(out)))
    if not m or m.group(1) not in "1234": return "no answer in time", out[:300]
    rest = m.group(3)
    if m.group(1) == "1": return "as in rc1", MOVES - int(m.group(2))
    if m.group(1) == "3": return "aren't over after the moves", rest[-200:]
    if m.group(1) == "4": return "write otherwise", rest[:400]
    return ("stop and say why" if re.match(r"some \(+stops\b", rest) else "end otherwise"), rest[:400]

total, moves = 0, []
with ThreadPoolExecutor(NPROC) as pool:
    results = list(pool.map(one_part, parts))
    (project / "src" / "Lib.antt").write_text("".join(f"pub mod {r[0]}Image\npub mod Run{r[0]}\n" for r in results if r[2]))
    for r, (code, out, err) in zip(results, pool.map(lambda r: run([ANTT, "check", f"src/Run{r[0]}.antt"], project, 400) if r[2] else (0, "", ""), results)):
        if code != 0: sys.exit(f"{r[0]} doesn't check, so nothing was run:\n" + "\n".join((out + err).splitlines()[:8])[:1500])
    for r in results: total += r[1]
    print(f"{total} programs to run", flush=True)
    done = 0
    waiting = {pool.submit(run, [ANTT, "nf", "--whole", *ROOM, "--step-limit", "200000000000", f"src/Run{r[0]}.antt", t], project, LIMIT): (r, t) for r in results if r[2] for t in r[2]}
    for w in as_completed(waiting):
        (r, t), (code, out, err) = waiting[w], w.result()
        part, i = t.split("_"); done += 1
        kind, shown = judge(out) if out.strip() else ("out of memory" if "--memory-limit" in err else "no answer in time", err.strip()[-160:])
        KINDS[kind] += 1
        if kind == "as in rc1": moves.append(shown)
        else: print(f"{kind.upper()}: {r[0]} {r[5][part].get(int(i), t)[:130]}\n      {shown}", flush=True)
        if done % 25 == 0: print(f"... {done} done, {KINDS['as in rc1']} as in rc1", flush=True)
for r in results:
    for l in r[4]: print("left out:", l[:200])
assert sum(KINDS.values()) == total, "each program is counted once"
print(f"{total} programs ran: " + ", ".join(f"{n} {k}" for k, n in KINDS.items() if n or k == "as in rc1") + f"; {sum(r[3] for r in results) - total} left out" +
    (f"; the longest took {max(moves)} moves" if moves else ""))
