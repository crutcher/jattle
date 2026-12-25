#!/usr/bin/env python3
"""Finds the paths of a call at variables by itself, and writes them down as lemmas that `refl` proves. The file says which it left out.

  ./paths.py NAME 'x y' '[ gcd_fn, int 0 x, int 0 y ]'      writes src/NAMEPaths.antt and prints the tree

A path goes from the start, or from the head of a loop, to the next head or to the end. At a head the state keeps only the places
that are read later (found in the lowered code), and what changes there becomes a variable. So what is left to prove is about
numbers alone: which tests can be true, and what one turn does.  -o 'sle mul' opens these words on the way, -m 3000 steps at most,
-p 60 paths at most, -a 'slt 64 p 0 = false' only the paths on which this test has this answer.
"""
import argparse, os, re, shutil, subprocess, sys
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path
from queue import Queue
from short import short

HERE = Path(__file__).resolve().parent
ap = argparse.ArgumentParser(); ap.add_argument("name"); ap.add_argument("vars"); ap.add_argument("call")
ap.add_argument("-o", default=""); ap.add_argument("-a", action="append", default=[], help="an answer taken for granted, as in -a 'slt 64 p 0 = false'"); ap.add_argument("-m", type=int, default=3000); ap.add_argument("-p", type=int, default=60); ap.add_argument("-j", type=int, default=6)
A = ap.parse_args(); OPEN = ("same_word band " + A.o).split(); VARS = A.vars.split()
IMAGE = (HERE / "src/Image.antt").read_text()
WORDS = re.findall(r"^unfoldable pub (\w+) :", (HERE / "src/Words.antt").read_text(), re.M)

# ---- the lowered bodies: what each statement reads, writes and where it goes
def balanced(s, i):
    d = 0
    for j in range(i, len(s)):
        d += s[j] == "("; d -= s[j] == ")"
        if d == 0: return j
class Body:
    def __init__(self, n):
        m = re.search(rf"^-- ([^\n]*)\nabbrev pub body_{n} : Body\nbody_{n} = ([^\n]*)", IMAGE, re.M); text = m[2]
        self.names = dict((int(a), b) for a, b in re.findall(r"(\d+) ([^,\s]+)(?:,|$)", m[1].split("   ")[-1])); self.stmts = {}
        for l in re.finditer(r"leaf (\d+) \(", text):
            self.stmts[int(l[1])] = text[l.end():balanced(text, l.end() - 1)]
        self.succ, self.use, self.defs = {}, {}, {}
        for p, s in self.stmts.items():
            kind = s.split()[0]; to = [p + 1]
            if kind == "goto": to = [int(s.split()[1])]
            if kind == "ifnot": to = [p + 1, int(s.split()[-1])]
            if kind == "ret": to = []
            self.succ[p] = [t for t in to if t in self.stmts]
            self.use[p] = {(a, int(b)) for a, b in re.findall(r"\b(slot|ssa) (\d+)", s)} | {("slot", int(b)) for b in re.findall(r"\bdefined (\d+)", s)}
            d = re.match(r"\w+ \(some (\d+)\)", s); self.defs[p] = {("ssa", p)} | ({("slot", int(d[1]))} if d else set())
            if kind == "newvar": self.defs[p].add(("slot", int(s.split()[1])))
        self.live = {p: set() for p in self.stmts}; again = True
        while again:
            again = False
            for p in self.stmts:
                new = self.use[p] | (set().union(*(self.live[t] for t in self.succ[p])) - self.defs[p])
                if new != self.live[p]: self.live[p] = new; again = True
        self.reach = {}
        for p in self.stmts:
            seen, go = set(), list(self.succ[p])
            while go:
                q = go.pop()
                if q not in seen: seen.add(q); go += self.succ[q]
            self.reach[p] = seen
        self.heads = {t for p in self.stmts for t in self.succ[p] if t <= p}
    def around(self, p):
        """The head of the innermost loop with p in it"""
        hs = [h for h in self.heads if p == h or (p in self.reach[h] and h in self.reach[p])]
        return max(hs) if hs else None
BODIES = {}
def body(n):
    if n not in BODIES: BODIES[n] = Body(n)
    return BODIES[n]
HEADS = []         # the loops that a test at variables keeps going: found on the way. The others just run
class NewHead(Exception): pass

# ---- printed terms
def split(s, sep):
    out, d, last, i = [], 0, 0, 0
    while i < len(s):
        if s[i] in "({[": d += 1
        if s[i] in ")}]": d -= 1
        if d == 0 and s.startswith(sep, i): out.append(s[last:i]); i += len(sep); last = i; continue
        i += 1
    return out + [s[last:]]
def strip(s):
    s = s.strip()
    while s.startswith("(") and balanced(s, 0) == len(s) - 1: s = s[1:-1].strip()
    return s
def items(s): return [strip(x) for x in split(strip(s), " ∷ ")[:-1]]
def frames(s):
    out = []
    for r in items(strip(s)[4:]):
        f = dict((a.strip(), b.strip()) for a, b in (x.split(" = ", 1) for x in split(strip(strip(r)[6:].strip())[1:-1], "; ")))
        out.append({"body": int(f["body"]), "pc": int(f["pc"]), "slot": [None if x == "none" else strip(x[5:]) for x in items(f["slots"])],
                    "ssa": [None if x == "none" else strip(x[5:]) for x in items(f["vals"])], "sps": items(f["sps"])})
    return out
NUM = {"2^64": "18446744073709551616", "2^63": "9223372036854775808"}
def code(s):
    s = re.sub(r"\s+", " ", s)
    for a, b in NUM.items(): s = s.replace(a, b)
    return s
def words_in(s): return set(re.findall(r"[A-Za-z_][\w']*", s))

# ---- running
DIRS = Queue(); subprocess.run([str(HERE / "look.sh"), A.vars, A.call], capture_output=True, env={**os.environ, "LOOKDIR": f"look_{A.name}"})      # makes the project in which words are shut
for i in range(A.j):
    d = HERE / f".cache/paths/{A.name}/{i}"; shutil.rmtree(d, ignore_errors=True); shutil.copytree(HERE / f".cache/look_{A.name}", d); DIRS.put(d)
PRIMS = re.findall(r"^  (\w+) : Primitive$", (HERE / "src/Kernel.antt").read_text(), re.M)
FNS = sorted(set(re.findall(r"^abbrev pub (\w+_fn) ", IMAGE, re.M)))
USES = f"""from Prim.Native.Nat use bit_and, bit_or, bit_xor, suc, zero, ℕ, ◌*◌, ◌+◌, ◌-◌, ◌/◌, ◌%◌, ◌^◌, ◌≤◌, ◌<◌
from native.Bool use eqb, leb, ltb
from std.Bool use Bool, cond, false, not, true
from std.List use List, [], ◌∷◌
from std.Option use Option, none, some
from base.Image use {', '.join(FNS)}
from base.Kernel use Out, State, Val, gives, throws, blank, bool, done, empty, flt, fn, int, more, md, nothing, obj, prim, raised, ref, run, str, sym, tup, ty, {', '.join(PRIMS)}
from base.Fast use fast, trim
from base.Run use calling
"""
def nf(defs, name):
    d = DIRS.get()
    try:
        used = sorted(words_in(defs) & set(WORDS) | set(OPEN))
        (d / "src/Looking.antt").write_text(USES + "from base.Look use asked, gives_, set, set_slot, tags_at\nfrom base.Words use " + ", ".join(used) + "\n" + defs)
        p = subprocess.run(["./run.sh", "nf", "src/Looking.antt", name], cwd=d, capture_output=True, text=True, timeout=300)
        return "\n".join(l for l in (p.stdout + p.stderr).splitlines() if "note:" not in l)
    finally: DIRS.put(d)
def typed(vs): return " → ".join([v[1] for v in vs] + [""]) if vs else ""
def ask(vs, name, ty, term):
    return f"{name} : {typed(vs + [('z_', 'ℕ')])}{ty}\nunfolding {' '.join(OPEN)}\n{name} {' '.join(v[0] for v in vs)} z_ = {term}\n"
def advance(vs, s, skip):
    """The number of steps from s to a test, an end or a head, and what is there. skip: s stands at a head itself"""
    n = 0; start = s
    if skip: n = 1
    while n < A.m:
        out = nf(ask(vs, "the_tags", "List ℕ", f"tags_at {'[ ' + ', '.join(map(str, HEADS)) + ' ]' if HEADS else '[]'} 200 (fast {n} ({s}))"), "the_tags")
        head = re.sub(r"^λ[^.]*\. *", "", " ".join(out.split())); head = re.sub(r"(std|base|Prim|native)(\.[A-Za-z_]+)*\.", "", head)
        got = 0
        while m := re.match(r"1 ∷ |◌∷◌ (\{[^}]*\} )?1 \(", head): head = head[m.end():]; got += 1
        n += got
        if got == 200: continue
        t = re.match(r"([2-5]) ∷|◌∷◌ (?:\{[^}]*\} )?([2-5]) \(", head); kind = {"2": "done", "3": "raised", "4": "stuck", "5": "head"}[t[1] or t[2]] if t else "waits"
        if not t and got == 0 and "error" in out[:400].lower(): raise SystemExit(out[:1500])
        at = n - 1 if kind in ("waits", "stuck") else n      # a wait shows in the state after the step
        if at < 0: raise SystemExit("nothing runs: " + out[:800])
        return kind, at, short(nf(ask(vs, "the_state", "State", f"fast {at} ({start})"), "the_state"))
    return "long", n, ""

# ---- the walk
closed = {}
def truth(t):
    """A test without variables: what it is, by computing"""
    if t not in closed:
        f = HERE / "src/PathsTry.antt"; ws = sorted(words_in(t) & set(WORDS))
        d = HERE / f".cache/real_{A.name}"; shutil.rmtree(d, ignore_errors=True); (d / "src").mkdir(parents=True); (d / ".cache").mkdir()
        for x in ("Words", ): shutil.copy(HERE / f"src/{x}.antt", d / "src")
        shutil.copy(HERE / "run.sh", d); (d / "src/Lib.antt").write_text("pub mod Words\npub mod Try\n")
        (d / "src/Try.antt").write_text("from Prim.Native.Nat use suc, zero, ℕ, ◌*◌, ◌+◌, ◌-◌, ◌/◌, ◌%◌, ◌^◌\nfrom native.Bool use eqb, leb, ltb\nfrom std.Bool use Bool, cond, false, not, true\n"
            + (f"from base.Words use {', '.join(ws)}\n" if ws else "") + "t : Bool\n" + (f"unfolding {' '.join(ws)}\n" if ws else "") + f"t = {t}\n")
        out = subprocess.run(["./run.sh", "nf", "src/Try.antt", "t"], cwd=d, capture_output=True, text=True).stdout
        closed[t] = (f"closed_{len(closed) + 1}", "true" if re.search(r"\btrue\b", out) else "false" if re.search(r"\bfalse\b", out) else None, ws)
    return closed[t]
heads, lemmas, todo, notes = {}, [], [], []
SAFE = re.compile(r"[a-z][a-z0-9]*$"); TAKEN = {"as", "in", "let", "from", "use", "mod", "data", "record", "where", "elim", "not", "set", "trim", "fast", "bool", "int", "flt", "fn", "ty", "ref", "run", "done", "obj", "prim", "more", "some", "none", "cond"} | set(WORDS) | set("hs")
def generalise(vs, s):
    """The state at a head: its name, its variables with their types, and what they are here. A word of the top frame becomes a
    variable, and so does one inside a struct or in a frame below if it isn't a fixed number"""
    fs = frames(s); f = fs[0]; b = body(f["body"]); live = b.live[f["pc"]]; new, args, keep = [], [], {"slot": [], "ssa": []}; seen = set(); cuts = []
    def variable(want, type_, t):
        n = want if SAFE.match(want) and want not in TAKEN and want not in seen else None; k = 1
        while n is None or n in seen: n = f"{want if re.match(r'[sv][0-9]+$', want) else 'w'}{'x' if re.match(r'[sv][0-9]+$', want) else ''}{k}"; k += 1
        seen.add(n); new.append((n, type_)); t = code(strip(t)); args.append(t if re.match(r"[\w']+$", t) else f"({t})"); return n
    def value(v, want, any_):
        m = re.match(r"(int \d+|bool|flt (?:true|false)) (.*)$", v, re.S)
        if m: return f"{m[1]} {variable(want, 'Bool' if m[1] == 'bool' else 'ℕ', m[2])}" if any_ or open_(m[2], vs) else code(v)
        out, p = "", 0
        for m in re.finditer(r"\((?=(int \d+|bool|flt (?:true|false)) )", v):
            if m.start() < p: continue
            e = balanced(v, m.start()); out += v[p:m.start()] + "(" + value(v[m.start() + 1:e], want, False) + ")"; p = e + 1
        return code(out + v[p:])
    def name(g, kind, i): n = body(g["body"]).names.get(i, "") if kind == "slot" else ""; return n if SAFE.match(n) and n not in TAKEN else f"{'s' if kind == 'slot' else 'v'}{i}"
    def one(kind, i, v):
        if (kind, i) not in live or v is None: return "none"
        keep[kind].append(i); return f"some ({value(v, name(f, kind, i) if name(f, kind, i) not in seen else ('s' if kind == 'slot' else 'v') + str(i), True)})"
    show = lambda l: "[ " + ", ".join(l) + " ]" if l else "[]"
    top = f"record {{ body = {f['body']}; pc = {f['pc']}; sps = {show(f['sps'])};\n  slots = {show([one('slot', i + 1, v) for i, v in enumerate(f['slot'])])};\n  vals = "
    vals = [one("ssa", i + 1, v) for i, v in enumerate(f["ssa"])]; top += (show(vals) if set(vals) != {"none"} else f"blank {len(vals)}") + " }"
    under = []
    for g in fs[1:]:
        c = body(g["body"]); out = set().union(*(c.live[t] for t in c.succ[g["pc"]])) - c.defs[g["pc"]]; k = {a: [i + 1 for i, v in enumerate(g[a]) if v is not None and (a, i + 1) in out] for a in ("slot", "ssa")}
        cuts.append(k); put = lambda a: show([f"some ({value(v, name(g, a, i + 1), False)})" if i + 1 in k[a] else "none" for i, v in enumerate(g[a])]) if k[a] else f"blank {len(g[a])}"
        under.append(f"record {{ body = {g['body']}; pc = {g['pc']}; sps = {show(g['sps'])}; slots = {put('slot')}; vals = {put('ssa')} }}")
    return f["body"], f["pc"], new, args, [keep] + cuts, f"run [ {', '.join([top] + under)} ]"
def open_(t, vs): return bool(words_in(t) & {v[0] for v in vs})
def arguments(s):
    out, i = [], 0; s = s.strip()
    while i < len(s):
        j = balanced(s, i) + 1 if s[i] == "(" else (re.compile(r"\s|$").search(s, i).start()); out.append(s[i:j]); i = j
        while i < len(s) and s[i].isspace(): i += 1
    return out[:3]
def walk(job):
    """One look: from a path (its start, the answers so far) to its next stop"""
    vs, start, skip, s, facts, uses, total, seen = job
    kind, at, st = advance(vs, s, skip and total == 0)
    total += at
    if kind in ("done", "raised"): return [("end", job, total, code(st), facts, uses)]
    if kind == "head": return [("head", job, total, st, facts, uses)]
    if kind in ("stuck", "long"): return [("note", job, total, kind, facts, uses)]
    if not frames(st): raise SystemExit("a state that can't be read: " + st[:1500])
    fs = frames(st); f = fs[0]; here = tuple((g["body"], g["pc"]) for g in fs)
    if here in seen:
        for b, p in here:
            h = body(b).around(p)
            if h is not None: raise NewHead(b * 1000 + h)
    seen = seen | {here}
    stmt = body(f["body"]).stmts[f["pc"]]; m = re.match(r"ifnot \((slot|ssa) (\d+)\) \d+$", stmt); v = f[m[1]][int(m[2]) - 1] if m else ""
    known = {t: (b, f"h{i + 1}") for i, (t, b) in enumerate(facts)}
    if stmt.startswith("call ") and not m:      # a primitive that waits: go through its choices with the answers that there are
        out = strip(short(nf(ask(vs, "the_out", "Option Out", f"asked (fast {at} ({s}))"), "the_out"))); more = []; out = strip(out[5:]) if out.startswith("some ") else ""
        while re.match(r"\(?cond ", out):
            if out[0] == "(": out = out[1:balanced(out, 0)] + out[balanced(out, 0) + 1:]      # printed as (cond t) a b
            t, a, b = arguments(out[5:]); t = code(strip(t))
            if not open_(t, vs):
                n, is_, _ = truth(t)
                if not is_: break
            elif t in known: is_, n = known[t]
            else: return [("go", (vs, start, skip, s, facts + [(t, is_)], uses, total - at, seen - {here})) for is_ in ("true", "false")]
            more.append(n); out = strip(a if is_ == "true" else b)
        if out.startswith("throws "): return [("end", job, total + 1, f"raised ({code(strip(out[7:]))})", facts, uses + more)]
        if out.startswith("gives "): return [("go", (vs, start, skip, f"gives_ ({code(strip(out[6:]))}) ({code(st)})", facts, uses + more, total + 1, seen))]
    if not m or not v or not v.startswith("bool "): return [("note", job, total, f"body_{f['body']} place {f['pc']} waits for more than a test: {stmt}" + (f", which is {out[:300]}" if stmt.startswith("call ") else ""), facts, uses)]
    t = code(strip(v[5:])); put = lambda b: f"{'set' if m[1] == 'ssa' else 'set_slot'} {m[2]} (bool {b}) ({code(st)})"
    if not open_(t, vs):
        n, b, _ = truth(t)
        return [("go", (vs, start, skip, put(b), facts, uses + [n], total, seen))] if b else [("note", job, total, f"a closed test that doesn't compute: {t}", facts, uses)]
    if t in known: return [("go", (vs, start, skip, put(known[t][0]), facts, uses + [known[t][1]], total, seen))]
    return [("go", (vs, start, skip, put(b), facts + [(t, b)], uses + [f"h{len(facts) + 1}"], total, seen)) for b in ("true", "false")]

def main():
    jobs = [([(v, "ℕ") for v in VARS], "start", False, f"calling {A.call} []", [tuple(a.rsplit(" = ", 1)) for a in A.a], [], 0, frozenset())]; done = 0
    with ThreadPoolExecutor(A.j) as pool:
        while jobs:
            try: results = [r for rs in pool.map(walk, jobs) for r in rs]; jobs = []
            except NewHead as e:
                if e.args[0] in HEADS: raise
                HEADS.append(e.args[0]); heads.clear(); lemmas.clear(); notes.clear(); write(); return main()
            for r in results:
                if r[0] == "go": jobs.append(r[1]); continue
                kind, job, total, st, facts, uses = r; vs, start, skip = job[:3]; done += 1
                if kind == "head":
                    b, p, hv, args, keep, text = generalise(vs, st); name = f"head_{b}_{p}"
                    if name not in heads:
                        heads[name] = (hv, text); jobs.append((hv, name, True, " ".join([name] + [v[0] for v in hv]) , [], [], 0, frozenset()))
                    elif heads[name] != (hv, text): notes.append(f"{name} is reached from {start} with other places filled: look at this one by hand"); continue
                    lemmas.append((start, vs, facts, uses, total, keep, name, args))
                elif kind == "end": lemmas.append((start, vs, facts, uses, total, None, strip(st), None))
                else: notes.append(f"from {start}, after {total} steps under {[f'{t} is {b}' for t, b in facts]}: {st}")
            if done + len(jobs) > A.p: notes.append(f"stopped at {A.p} paths; {len(jobs)} were open"); break
            write()                      # so that a look at a head can use its name
    write(); report()
HEAD_FILE = None
def head_moves():
    """for each head: equal values, equal heads. So a path can end at the head as the arithmetic writes it"""
    out = []
    for n, (vs, _) in heads.items():
        k = range(len(vs))
        if vs: out.append(f"pub {n}_is : " + "".join(f"{{a{i} b{i} : {vs[i][1]}}} → " for i in k) + "".join(f"a{i} ≡ b{i} → " for i in k) + f"{n} {' '.join(f'a{i}' for i in k)} ≡ {n} {' '.join(f'b{i}' for i in k)}\n{n}_is {' '.join(f'p{i}' for i in k)} = λ i. {n} {' '.join(f'(p{i} i)' for i in k)}")
    return "\n".join(out)
def head_defs(): return "\n".join(f"abbrev pub {n} : {typed(vs)}State\n{n} {' '.join(v[0] for v in vs)} = {t}" for n, (vs, t) in heads.items())
def listed(l): return "[ " + ", ".join(map(str, l)) + " ]" if l else "[]"
def lemma(i, l):
    start, vs, facts, uses, total, keep, end, args = l; name = f"{'from' if start == 'start' else start}_{i}"; vs_ = " ".join(v[0] for v in vs)
    s = f"calling {A.call} []" if start == "start" else f"{start} {vs_}"; left = f"fast {total} ({s})"
    if keep is not None: left = f"prune {listed([f'({listed(c['slot'])}, {listed(c['ssa'])})' for c in keep])} ({left})"
    bind = "".join(f"({v} : {t}) → " for v, t in vs); hyp = "".join(f"{t} ≡ {b} → " for t, b in facts)
    sig = f"pub {name} : {bind}{hyp}{left} ≡ {' '.join([end] + args) if args is not None else end}"
    return f"{sig}\nunfolding {' '.join(OPEN)}\n{name} {vs_}{''.join(f' h{k + 1}' for k in range(len(facts)))} = " + (f"rw ({', '.join(uses)}) refl" if uses else "refl")
def trimmed_uses(uses, text):
    ws = words_in(text); out = []
    for l in uses.splitlines():
        a, b = l.split(" use "); ns = [n for n in b.split(", ") if n in ws or n in ("[]", "ℕ") or (n[0] == "◌" and f" {n[1:-1]} " in text) or (n == "◌∷◌" and "[ " in text)]
        if ns: out.append(f"{a} use {', '.join(ns)}")
    return "\n".join(out) + "\n"
def write():
    ls = [lemma(i + 1, l) for i, l in enumerate(lemmas)]; body_ = head_defs() + "\n\n" + head_moves() + "\n\n" + "\n\n".join(ls)
    cl = "\n".join(f"{n} : {t} ≡ {b}\n" + (f"unfolding {' '.join(ws)}\n" if ws else "") + f"{n} = refl" for t, (n, b, ws) in closed.items() if b)
    used = sorted((words_in(body_ + cl) & set(WORDS)) | set(OPEN))
    (HERE / f"src/{A.name}Paths.antt").write_text(f"-- Written by paths.py {A.name} '{A.vars}' '{A.call}': {extent()}\n"
        + trimmed_uses(USES + f"from base.Cuts use prune\nfrom base.Words use {', '.join(used)}\n", cl + body_) + "from std.Path use refl, ◌≡◌\n\n" + (cl + "\n\n" if cl else "") + body_ + "\n")
    for i in range(A.j): (HERE / f".cache/paths/{A.name}/{i}/src/Heads.antt").write_text(USES + "from base.Words use " + ", ".join(used) + "\n" + head_defs() + "\n")
def extent():
    full = "every path of this call, from its start or a loop's head to the next head or the end"
    if not notes and not A.a: return full
    return "paths of this call, from its start or a loop's head to the next head or the end." + "".join(f"\n-- Only where {a}" for a in A.a) + "".join(f"\n-- NOT FOLLOWED: {code(n)[:300]}" for n in notes)
def report():
    for i, l in enumerate(lemmas):
        start, vs, facts, uses, total, keep, end, args = l
        print(f"{i + 1:3} from {start}, {total} steps, to {' '.join([end] + args) if args is not None else end[:300]}"); [print(f"      {t} is {b}") for t, b in facts]
    for n in notes: print("NOT FOLLOWED:", n)
_ask = ask
def ask(vs, name, ty, term): return head_defs() + "\n" + _ask(vs, name, ty, term)
main()
