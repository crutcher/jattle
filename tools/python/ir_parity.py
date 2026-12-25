#!/usr/bin/env python3
"""IR parity with JuliaLowering (#368): how much of verne's lowered code is Julia's, statement by statement.

    tools/python/ir_parity.py                       the construct corpus, then 300 generated programs, seed 1
    tools/python/ir_parity.py --fuzz 1000 --seed 7
    tools/python/ir_parity.py --no-build --markdown  as tables, for an issue comment
    tools/python/ir_parity.py --show 3               each construct's three worst cases, side by side

Each program goes through lower's driver (`ir`, crates/verne/lower/driver) and through Julia 1.14's
`Meta.lower` (`ir` in tools/julia/difftest/lower.jl), a top-level statement at a time, each lowered in the
module the statements before it left. Both write each statement's code, and the code of each method it
defines, as `ir`'s `Show` writes statements (`%3`, `_1`, `Main.x`, `goto #7 if not %3`).

Two statements are the same up to renumbering (#368): their forms and globals and literals are equal, a
slot is the same named slot (a temporary, unnamed or `tmp`, any temporary, one to one), an SSA value
names the statement paired with the other's, and a jump lands where the other's does in the pairing.
The pairing is the longest common subsequence of the statements with their numbers left out; a pair
whose numbers don't agree doesn't count. A code's parity is its pairs over the longer code's length.

It reports, and never fails on a difference: the difftest is informative until a milestone's forms
reach parity (#368).
"""

import argparse
import difflib
import random
import re
import subprocess
import sys
from collections import Counter, defaultdict

import difftest as dt
from toolkit import ROOT


# ---- The construct corpus

# Programs by construct. Only the last top-level statement is scored, with the methods it defines: the
# ones before it set up the globals it reads.
CORPUS = {
    "calls": [
        "print(1)",
        "print(1, 2)",
        "x = 1\nprint(x)",
        "print(1 + 2 * 3)",
        "x = 1\nx + 1",
        "f(a; k = 1) = a\nf(1, k = 2)",
        "1 < 2 < 3",
        "(1, 2)",
    ],
    "assignments": [
        "x = 1",
        "x = 1\ny = x + 1",
        "x = 1\nx += 2",
        "let a = 1\n a + 2\nend",
        "let a = 1\n a = a + 1\n a\nend",
        "a, b = 1, 2",
        "let\n local a\n a = 3\nend",
        "global g = 4",
    ],
    "if/while": [
        "x = 1\nif x < 2\n print(1)\nend",
        "x = 1\nif x < 2\n print(1)\nelse\n print(2)\nend",
        "x = 1\nx < 2 ? 3 : 4",
        "x = true\nx && print(1)",
        "x = false\nx || print(1)",
        "x = 0\nwhile x < 3\n global x = x + 1\nend",
        "let i = 0\n while i < 3\n  i = i + 1\n end\nend",
        "for i in 1:3\n print(i)\nend",
    ],
    "functions": [
        "function f end",
        "f(x) = x + 1",
        "function f(a, b::Int)\n a + b\nend",
        "function f(xs...)\n xs\nend",
        "f(x) = x + 1\nf(2)",
        "function f(x)\n y = x * 2\n return y\nend",
        "abstract type A end",
        "struct S\n a\nend",
    ],
    "#self#": [
        "g() = 1",
        "f(n) = n < 1 ? 0 : f(n - 1)",
        "f(x, y = 1) = x + y",
        "function f(x)\n f\nend",
    ],
    "where": [
        "Vector{T} where T",
        "Vector{T} where T<:Integer",
        "A where T>:Int",
        "A where Int<:T<:Number",
        "Pair{T, S} where {T, S<:T}",
        "Vector{<:Integer}",
        "Pair{<:Integer, >:Int}",
        "Pair{<:Integer, T} where T",
    ],
}


def text_int(src):
    """A program's text as the case operand the oracle and driver read: its bytes, big-endian."""
    return int.from_bytes(src.encode(), "big")


# ---- Reading the answers

def parse_answer(hexed):
    """A driver's or Julia's answer: the list of codes, each `(kind, slotnames, statements)` with kind
    `top` or `body`, and whether it stopped at a lowering error. `None` if the program didn't parse."""
    if hexed in ("error", "none", dt.TOO_SLOW, "refused"):
        return None
    text = bytes.fromhex(hexed).decode("utf-8", "replace")
    codes, error = [], False
    for ln in text.split("\n"):
        if ln in ("top", "body"):
            codes.append((ln, None, []))
        elif ln == "error":
            error = True
        elif ln.startswith("slots ") and codes and codes[-1][1] is None:
            names = ln[len("slots "):]
            codes[-1] = (codes[-1][0], names.split(",") if names else [], codes[-1][2])
        elif ln and codes:
            codes[-1][2].append(ln)
    return [(k, s or [], c) for k, s, c in codes], error


def split_args(inner):
    """A call's arguments: `inner` split at its commas outside parentheses."""
    out, depth, start = [], 0, 0
    for i, ch in enumerate(inner):
        if ch == "(":
            depth += 1
        elif ch == ")":
            depth -= 1
        elif ch == "," and depth == 0:
            out.append(inner[start:i].strip())
            start = i + 1
    rest = inner[start:].strip()
    if rest or out:
        out.append(rest)
    return out


GLOBAL = re.compile(r"^([A-Za-z_]\w*)\.(.+)$")
CALLEE = re.compile(r"^(%\d+|_\d+|[A-Za-z_]\w*\..+)$")


def operand(s):
    """An operand: `('ssa', k)`, `('slot', k)`, `('g', module, name)`, or `('lit', text)`."""
    if re.fullmatch(r"%\d+", s):
        return ("ssa", int(s[1:]))
    if re.fullmatch(r"_\d+", s):
        return ("slot", int(s[1:]))
    if s.startswith("$("):
        return ("lit", s)
    m = GLOBAL.match(s)
    if m and "(" not in m.group(1):
        return ("g", m.group(1), m.group(2))
    return ("lit", s)


def call_or_atom(s):
    """A call, `('call', [callee, args...])`, or an operand, `('atom', x)`. A literal's constructor
    (`Int64(0x1)`, `Tuple(...)`) isn't a callee: a callee is an SSA value, a slot or a global."""
    if s.endswith(")"):
        depth = 0
        for i in range(len(s) - 1, -1, -1):
            if s[i] == ")":
                depth += 1
            elif s[i] == "(":
                depth -= 1
                if depth == 0:
                    head, inner = s[:i], s[i + 1:-1]
                    if head.startswith("$("):
                        return ("expr", head[2:-1], tuple(operand(a) for a in split_args(inner)))
                    if CALLEE.match(head):
                        return ("call", (operand(head),) + tuple(operand(a) for a in split_args(inner)))
                    break
    return ("atom", operand(s))


def top_assign(s):
    """Where `s` has its assignment's ` = `, outside parentheses, or -1."""
    depth = 0
    for i, ch in enumerate(s):
        if ch == "(":
            depth += 1
        elif ch == ")":
            depth -= 1
        elif depth == 0 and s.startswith(" = ", i):
            return i
    return -1


def statement(s):
    """A statement, read from `ir`'s `Show` text, as a tuple whose first element is its form. Verne's
    forms that are one of Julia's calls are read as that call (`declare_function f` is
    `Core.define_method(Main, :f)`); its others keep forms of their own, which no Julia statement has."""
    if s in ("latestworld", "unreachable"):
        return (s,)
    m = re.fullmatch(r"goto #(\d+) if not (.+)", s)
    if m:
        return ("gotoifnot", operand(m.group(2)), ("label", int(m.group(1))))
    m = re.fullmatch(r"goto #(\d+)", s)
    if m:
        return ("goto", ("label", int(m.group(1))))
    if s.startswith("return "):
        return ("return", operand(s[len("return "):]))
    m = re.fullmatch(r"(newvar|isdefined) (.+)", s)
    if m:
        return (m.group(1), operand(m.group(2)))
    m = re.fullmatch(r"declare_function (.+)", s)
    if m:
        return ("call", (("g", "Core", "define_method"), ("lit", "Main"), ("lit", ":" + m.group(1))))
    m = re.fullmatch(r"define_method (.+?)\((.*)\) body #\d+", s)
    if m:
        return ("define_method", ("g", "Main", m.group(1)), tuple(operand(a) for a in split_args(m.group(2))))
    for form in ("declare_type", "declare_struct"):
        if s.startswith(form + " "):
            return (form, ("lit", s[len(form) + 1:]))
    if s.startswith("new(") and s.endswith(")"):
        return ("new", tuple(operand(a) for a in split_args(s[4:-1])))
    at = top_assign(s)
    if at >= 0:
        return ("assign", operand(s[:at]), call_or_atom(s[at + 3:]))
    return call_or_atom(s)


# ---- Comparing

def temporary(name):
    """Whether a slot's name is a temporary's: unnamed, or JuliaLowering's `tmp`, or flisp's `#...`."""
    return name in ("", "tmp") or (name.startswith("#") and name != "#self#")


def leaves(x):
    """The numbered parts of a statement, in order: `('ssa', k)`, `('slot', k)` and `('label', k)`."""
    if isinstance(x, tuple):
        if len(x) == 2 and x[0] in ("ssa", "slot", "label") and isinstance(x[1], int):
            yield x
            return
        for y in x:
            yield from leaves(y)


def key(x, names):
    """A statement with its numbers left out: an SSA value `%`, a label `#`, a slot its name (a
    temporary `_`)."""
    if isinstance(x, tuple):
        if len(x) == 2 and isinstance(x[1], int):
            if x[0] == "ssa":
                return ("%",)
            if x[0] == "label":
                return ("#",)
            if x[0] == "slot":
                k = x[1]
                n = names[k - 1] if 1 <= k <= len(names) else "?"
                return ("_",) if temporary(n) else ("slot", n)
        return tuple(key(y, names) for y in x)
    return x


def compare_code(julia, verne):
    """Julia's code and verne's, each `(slotnames, statements)` as `statement` reads them: the pairs,
    as (Julia's index, verne's), from 0, of the statements that are the same up to renumbering."""
    (jn, js), (vn, vs) = julia, verne
    jk, vk = [key(s, jn) for s in js], [key(s, vn) for s in vs]
    sm = difflib.SequenceMatcher(None, jk, vk, autojunk=False)
    pairs = [(b.a + i, b.b + i) for b in sm.get_matching_blocks() for i in range(b.size)]
    # An operand matches only if the statements that made it matched (#1615): SSA values and jump
    # targets are looked up among the pairs that survive, and since a jump can go forward, the check is
    # repeated over the survivors until none is dropped. Pairs only ever drop out, so this ends.
    while True:
        good = surviving(pairs, js, vs)
        if len(good) == len(pairs):
            return good
        pairs = good


def surviving(pairs, js, vs):
    """The pairs, in order, whose operands match given `pairs`: an SSA operand names a paired statement,
    a jump lands on paired statements, and slots pair one to one, in the order the pairs first use them."""
    fwd = dict(pairs)
    vpaired = sorted(fwd.values())
    jpaired = sorted(fwd)

    def lands(lj, lv):
        # Where a jump lands: the first paired statement at or after its target, on each side.
        nj = next((i for i in jpaired if i >= lj - 1), None)
        nv = next((i for i in vpaired if i >= lv - 1), None)
        return (nj is None and nv is None) or (nj is not None and fwd[nj] == nv)

    slot_fwd, slot_back, good = {}, {}, []
    for i, j in pairs:
        ok, fw, bk = True, dict(slot_fwd), dict(slot_back)
        for (kind, a), (_, b) in zip(leaves(js[i]), leaves(vs[j])):
            if kind == "ssa":
                ok = fwd.get(a - 1) == b - 1
            elif kind == "label":
                ok = lands(a, b)
            else:
                ok = fw.setdefault(a, b) == b and bk.setdefault(b, a) == a
            if not ok:
                break
        if ok:
            slot_fwd, slot_back = fw, bk
            good.append((i, j))
    return good


def form(s):
    """A statement's kind, for the gap table: its form, and the callee when that is a global of Core or
    Base (`call Core.declare_global`, `slot = call Base.convert`)."""
    def call_kind(c):
        f = c[1][0]
        if f[0] == "g" and f[1] in ("Core", "Base"):
            return f"call {f[1]}.{f[2]}"
        if f[0] == "g":
            return "call Main global"
        return {"ssa": "call %", "slot": "call slot"}.get(f[0], "call ?")

    def atom_kind(x):
        if x[0] == "g":
            return "Main global" if x[1] == "Main" else f"{x[1]}.{x[2]}"
        return {"ssa": "%", "slot": "slot"}.get(x[0], "literal")

    if s[0] == "call":
        return call_kind(s)
    if s[0] == "atom":
        x = s[1]
        if x[0] == "lit" and x[1].startswith("quote("):
            return "quote (line info)"
        return "load " + atom_kind(x)
    if s[0] == "assign":
        lhs = "slot" if s[1][0] == "slot" else "global"
        rhs = call_kind(s[2]) if s[2][0] == "call" else ("atom " + atom_kind(s[2][1]) if s[2][0] == "atom" else s[2][0])
        return f"{lhs} = {rhs}"
    if s[0] == "expr":
        return "$(" + s[1] + ")"
    return s[0]


# ---- Scoring a case

class Tally:
    """Statements matched, and the longer side's count, summed; the unmatched statements by kind; the
    codes whose slot names are the same."""

    def __init__(self):
        self.matched = self.longer = self.codes = self.cases = 0
        self.same_slots = self.refused = self.julia_errors = self.cut = 0
        self.julia_gap = Counter()
        self.verne_gap = Counter()
        self.scores = []

    def parity(self):
        return self.matched / self.longer if self.longer else 1.0


def score_case(tally, jans, vans, last_only, src=None):
    """Adds one case to `tally`; its parity, or None when Julia didn't lower it. With `last_only`, only
    the last top-level statement and its bodies count."""
    j, v = parse_answer(jans), parse_answer(vans)
    if j is None or (j[1] and not j[0]):
        tally.julia_errors += 1
        return None
    jcodes, jerr = j
    vcodes, verr = v if v is not None else ([], True)

    def groups(codes):
        out = []
        for kind, names, stmts in codes:
            if kind == "top" or not out:
                out.append([])
            out[-1].append((names, stmts))
        return out

    jg, vg = groups(jcodes), groups(vcodes)
    if last_only:
        n = len(jg)
        jg, vg = jg[n - 1:], vg[n - 1:n]
    if len(vg) < len(jg):
        # Verne stopped earlier: at a lowering error (refused), or at a statement whose run stopped.
        if verr or v is None:
            tally.refused += 1
        else:
            tally.cut += 1
    matched = longer = 0
    for k, jgroup in enumerate(jg):
        vgroup = vg[k] if k < len(vg) else []
        for c, (jn, jsrc) in enumerate(jgroup):
            vn, vsrc = vgroup[c] if c < len(vgroup) else ([], [])
            js, vs = [statement(s) for s in jsrc], [statement(s) for s in vsrc]
            good = compare_code((jn, js), (vn, vs))
            tally.codes += 1
            tally.same_slots += [n if not temporary(n) else "" for n in jn] == [n if not temporary(n) else "" for n in vn]
            gj, gv = {i for i, _ in good}, {b for _, b in good}
            tally.julia_gap.update(form(s) for i, s in enumerate(js) if i not in gj)
            tally.verne_gap.update(form(s) for i, s in enumerate(vs) if i not in gv)
            matched += len(good)
            longer += max(len(js), len(vs))
        # A method body verne has and Julia doesn't.
        for vn, vsrc in vgroup[len(jgroup):]:
            vs = [statement(s) for s in vsrc]
            tally.verne_gap.update(form(s) for s in vs)
            longer += len(vs)
    tally.matched += matched
    tally.longer += longer
    tally.cases += 1
    p = matched / longer if longer else 1.0
    tally.scores.append((p, src, jans, vans))
    return p


# ---- Showing

def side_by_side(jans, vans):
    """Julia's code and verne's, one column each."""
    def lines(ans):
        p = parse_answer(ans)
        if p is None:
            return [str(ans)]
        out = []
        for kind, names, stmts in p[0]:
            out.append(f"-- {kind} [{','.join(names)}]")
            out += [f"{k + 1:3} {s}" for k, s in enumerate(stmts)]
        return out + (["error"] if p[1] else [])
    a, b = lines(jans), lines(vans)
    w = max([len(x) for x in a] + [20])
    return "\n".join(f"  {a[k] if k < len(a) else '':<{w}}  | {b[k] if k < len(b) else ''}"
                     for k in range(max(len(a), len(b))))


def report(by_construct, generated, markdown, show, top):
    pct = lambda t: f"{100 * t.parity():.0f}%"
    rows = [(name, t) for name, t in by_construct.items()] + ([("generated programs", generated)] if generated.cases else [])
    if markdown:
        print("| Construct | Cases | Statements matched | Parity | Codes with Julia's slot names | Verne refused |")
        print("|---|---:|---:|---:|---:|---:|")
        for name, t in rows:
            print(f"| {name} | {t.cases} | {t.matched} / {t.longer} | {pct(t)} | {t.same_slots} / {t.codes} | {t.refused} |")
    else:
        print(f"{'construct':<20} {'cases':>5} {'matched':>12} {'parity':>7} {'slots':>9} {'refused':>7}")
        for name, t in rows:
            print(f"{name:<20} {t.cases:>5} {f'{t.matched}/{t.longer}':>12} {pct(t):>7} "
                  f"{f'{t.same_slots}/{t.codes}':>9} {t.refused:>7}")
    total = Tally()
    for _, t in rows:
        total.julia_gap += t.julia_gap
        total.verne_gap += t.verne_gap
    for title, gap in (("Julia's statements verne doesn't emit", total.julia_gap),
                       ("Verne's statements Julia doesn't emit", total.verne_gap)):
        print()
        if markdown:
            print(f"**{title}**, by kind (top {top}):\n")
            print("| Kind | Statements |\n|---|---:|")
            for k, n in gap.most_common(top):
                print(f"| `{k}` | {n} |")
        else:
            print(f"{title}, by kind:")
            for k, n in gap.most_common(top):
                print(f"  {n:6}  {k}")
    if show:
        for name, t in rows:
            for p, src, jans, vans in sorted(t.scores, key=lambda s: s[0])[:show]:
                print(f"\n== {name}: {100 * p:.0f}%  {src!r}\n  {'julia':<20}    verne")
                print(side_by_side(jans, vans))


# ---- The command

def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--fuzz", type=int, default=300, help="how many programs to generate")
    ap.add_argument("--seed", type=int, default=1)
    ap.add_argument("--no-build", action="store_true", help="use the driver as it was last built")
    ap.add_argument("--markdown", action="store_true", help="tables in Markdown")
    ap.add_argument("--show", type=int, default=0, help="each construct's N worst cases, side by side")
    ap.add_argument("--top", type=int, default=20, help="how many kinds of statement the gap tables list")
    args = ap.parse_args()

    driver = dt.CRATES["lower"]["driver"]
    if not args.no_build:
        built = subprocess.run(["bazel", "build", driver], cwd=ROOT, capture_output=True, text=True)
        if built.returncode != 0:
            sys.exit(f"error: building {driver} failed:\n{built.stderr[-3000:]}")

    cases = [(name, src, True) for name, srcs in CORPUS.items() for src in srcs]
    rng = random.Random(args.seed)
    for _ in range(args.fuzz):
        c = dt.Choices(rng=rng)
        gen = dt.GENERATORS["lowerrun"] if c.draw(3) else dt.GENERATORS["typerun"]
        t = gen(c)
        cases.append(("generated programs", t.to_bytes((t.bit_length() + 7) // 8, "big").decode("utf-8", "replace"), False))
    lines = [dt.line("ir", [text_int(src)]) for _, src, _ in cases]
    got, want = dt.run_driver("lower", lines), dt.run_julia("lower", lines)
    if len(got) != len(lines) or len(want) != len(lines):
        sys.exit(f"error: {len(lines)} cases gave {len(got)} answers from the driver and {len(want)} from Julia")

    by_construct = {name: Tally() for name in CORPUS}
    generated = Tally()
    for (name, src, last_only), g, w in zip(cases, got, want):
        score_case(by_construct.get(name, generated), w, g, last_only, src)
    print(f"IR parity with Julia 1.14's lowering{f' (seed {args.seed})' if args.fuzz else ''}: "
          f"{sum(len(v) for v in CORPUS.values())} corpus programs, {args.fuzz} generated "
          f"({generated.julia_errors} Julia didn't lower, {generated.cut} cut short where verne's run stopped)\n")
    report(by_construct, generated, args.markdown, args.show, args.top)
    return 0


if __name__ == "__main__":
    sys.exit(main())
