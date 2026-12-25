#!/usr/bin/env python3
"""Differential testing of a crate against Julia: generated operations go through the crate's driver
and through Julia, and the results must agree.

    tools/python/difftest.py nat                       the regressions, then 1000 generated cases, seed 1
    tools/python/difftest.py nat --fuzz 20000 --seed 7
    tools/python/difftest.py nat --only mul            only some operations
    tools/python/difftest.py nat --replay '3 1 0 2'    one case, from its stream of choices
    tools/python/difftest.py nat --save                keep each shrunk failure as a regression
    tools/python/difftest.py types --case-timeout 5    report a case the driver takes over 5 s on as too slow
    tools/python/difftest.py types --only subinner --tally    count the answers by operation, and what
                                                       Julia said where the driver refused
    tools/python/difftest.py types --only subarm --refusals yes    also list the refusals where Julia
                                                       said yes, each case decoded where a decoder is known

Each crate has a driver (a Rattle binary that reads `op a b ...` lines with operands in hex), and an
operation table for Julia, `tools/julia/difftest/CRATE.jl`. The regressions in tests/difftest/CRATE/regressions.txt
run every time.

Cases are made as `crates/rattle/check` makes them (docs/design/testing.md): generators draw from a stream of
choices, and the stream is the case. A failure is shrunk by shrinking its stream, so no kind of operand
needs a shrinker of its own, and a shrunk case is always one the generators can make. A failure is
printed as its operation line and its stream, which `--replay` runs again. Regressions are kept as
operation lines, which stay the same when a generator changes and a stream would mean something else.

This file is the engine: running the driver and Julia, comparing, shrinking, the command. The generators
and each crate's operations are in `difftest_gens/` (#1768): a module for each crate with what only its
operations reach, and `common.py` with what several do. To add a generator, write it in its crate's
module and add a line to that module's `GENERATORS`; an operation is a line of its `CRATE`. Every name
there is a name here too (`difftest.gen_nat`). `difftest_split.py check` holds the layout, and
`difftest_split.py port` moves a change made to the old single file over to it.
"""

import argparse
import os
import pathlib
import random
import subprocess
import sys
import threading
import time

from toolkit import ROOT
from toolkit import julia_command
from crate_dirs import crate_path
from jtree import COMPARISON, PREFIX, Node, atom, source, template
from difftest_gens import *  # noqa: F401,F403
from difftest_gens import CRATES, GENERATORS  # noqa: F401

# How long one case may take in Julia, in seconds, before the run stops as hung (the first case includes
# Julia's start and compiling).
JULIA_PATIENCE = int(os.environ.get("DIFFTEST_PATIENCE", "300"))


# ---- Choices

class Choices:
    """The stream of choices of one case: drawn at random, or replayed from a stream given. A replayed
    draw takes the next choice, made no larger than its bound, and past the end it gives 0."""

    LIMIT = 8192

    def __init__(self, given=None, rng=None):
        self.given = given
        self.rng = rng
        self.made = []

    def draw(self, top):
        """A number from 0 to `top`."""
        i = len(self.made)
        if i >= self.LIMIT:
            value = 0
        elif self.given is not None:
            value = min(self.given[i], top) if i < len(self.given) else 0
        else:
            value = self.rng.randint(0, top)
        self.made.append(value)
        return value


def size(n):
    return n.bit_length()


def make_case(spec, ops, c):
    """The case that choices `c` make: an operation and its operands."""
    op = ops[c.draw(len(ops) - 1)]
    kinds = spec["ops"][op]
    args = [GENERATORS[kinds[0]](c)]
    if len(kinds) == 2 and op in spec.get("same", ()) and c.draw(4) == 4:
        args.append(args[0])
    else:
        args += [GENERATORS[kind](c) for kind in kinds[1:]]
    return (op, args)


def show_stream(stream):
    return " ".join(format(v, "x") for v in stream)


# ---- Running

def run_driver(crate, lines):
    """The driver's answers, CHUNK cases to a process. A chunk that takes longer than CHUNK_PATIENCE is
    rerun case by case, each given CASE_PATIENCE, and a case that still doesn't finish is answered
    TOO_SLOW (#622): one slow case costs a minute or so, and can't stall the run."""
    binary = ROOT / CRATES[crate]["binary"]

    def run(chunk, limit):
        try:
            done = subprocess.run([str(binary)], input="\n".join(chunk) + "\n", capture_output=True, text=True,
                                  timeout=limit)
        except subprocess.TimeoutExpired:
            return None
        if done.returncode != 0:
            sys.exit(f"error: the driver exited with {done.returncode}: {done.stderr[-2000:]}")
        return done.stdout.splitlines()

    out = []
    for at in range(0, len(lines), CHUNK):
        chunk = lines[at:at + CHUNK]
        got = run(chunk, CHUNK_PATIENCE[0])
        if got is None:
            got = []
            for text in chunk:
                one = run([text], CASE_PATIENCE[0])
                got += [TOO_SLOW] if one is None else one
        out += got
    return out


# The answer for a case the driver didn't finish in time, and the limits in seconds (lists, so that
# --timeout and --case-timeout can set them).
TOO_SLOW = "(too slow)"
CHUNK = 200
CHUNK_PATIENCE = [60.0]
CASE_PATIENCE = [10.0]


ORACLES = {}


def run_julia(crate, lines):
    """Julia's answers, from one process per crate that serves the whole run."""
    if crate not in ORACLES:
        oracle = ROOT / "tools/julia/difftest/oracle.jl"
        table = ROOT / f"tools/julia/difftest/{crate}.jl"
        ORACLES[crate] = subprocess.Popen(julia_command(str(oracle), str(table)),
                                          stdin=subprocess.PIPE, stdout=subprocess.PIPE, text=True)
    julia = ORACLES[crate]

    def feed():
        julia.stdin.write("\n".join(lines + ["end"]) + "\n")
        julia.stdin.flush()

    # Written from another thread, so that a large batch can't fill both pipes at once.
    writer = threading.Thread(target=feed)
    writer.start()
    out = []
    # Julia has no fuel: a case that never ends (a generator's bug, as a loop whose bound an `||` takes
    # away) would hang the run. A watchdog stops Julia when one case takes longer than JULIA_PATIENCE.
    progress = [time.monotonic()]
    hung = []

    done = []

    def watch():
        while julia.poll() is None and not hung and not done:
            if time.monotonic() - progress[0] > JULIA_PATIENCE:
                hung.append(len(out))
                julia.kill()
                return
            time.sleep(1)

    threading.Thread(target=watch, daemon=True).start()
    while True:
        answer = julia.stdout.readline()
        progress[0] = time.monotonic()
        if not answer:
            if hung:
                sys.exit(f"error: julia took over {JULIA_PATIENCE} s on case {hung[0]}, which may never end:\n"
                         f"  {lines[hung[0]]}")
            sys.exit("error: julia stopped before it answered")
        answer = answer.rstrip("\n")
        if answer == "end":
            done.append(True)
            writer.join()
            return out
        out.append(answer)


def compare(crate, cases):
    """For each case, None if the driver and Julia agree, or else both answers. A driver's `refused` agrees
    with any answer: verne refusing what it doesn't support is never a wrong answer (#5). So does a program
    of an operation in `MAY_REFUSE` that stops at `Unsupported`, if what it printed first is what Julia did.
    Julia's `open` agrees with any answer too: it marks a question Julia leaves undetermined, as a static
    parameter its method matching doesn't fix (#1230), where any answer verne proves is right."""
    lines = [line(op, args) for op, args in cases]
    if not lines:
        return []
    # A crate may put something else in the driver's cases, as `ir` puts Julia's lowered code (`ir_wires`).
    prepare = CRATES[crate].get("prepare")
    driver_lines = prepare(lines, lambda ls: run_julia(crate, ls)) if prepare else lines
    got, want = run_driver(crate, driver_lines), run_julia(crate, lines)
    if len(got) != len(lines) or len(want) != len(lines):
        sys.exit(f"error: {len(lines)} cases gave {len(got)} answers from the driver and {len(want)} from Julia")
    for text, g, w in zip(lines, got, want):
        if g == "unknown" or w == "unknown":
            side = "the driver" if g == "unknown" else "Julia"
            sys.exit(f"error: {side} doesn't know the operation in `{text}`: the operation tables are out of step")
    no = [g == "refused" or (op in MAY_REFUSE and stopped(g, w)) for (op, _), g, w in zip(cases, got, want)]
    REFUSED[0] += sum(no)
    verdicts = [None if g == w or n or w == "open" else (g, w) for g, w, n in zip(got, want, no)]
    if TALLY[0] is not None:
        for (op, args), w, n, v in zip(cases, want, no, verdicts):
            tally_case(TALLY[0], op, w, n, v)
            if n:
                TALLY[0][op].setdefault("cases", []).append((w, args))
    return verdicts


# Counts by operation for `--tally` (#1679), while it is on: None when off.
TALLY = [None]


def tally_case(tally, op, want, refused, verdict):
    """Count one case in `tally` under its operation: agreeing, too slow, differing, or refused, and a
    refusal also by Julia's answer (its first word, cut to 16 characters)."""
    counts = tally.setdefault(op, {"agree": 0, "differ": 0, "slow": 0, "refused": {}})
    if refused:
        word = (want.split() or [""])[0][:16]
        counts["refused"][word] = counts["refused"].get(word, 0) + 1
    elif verdict is None:
        counts["agree"] += 1
    elif slow(verdict):
        counts["slow"] += 1
    else:
        counts["differ"] += 1


def show_tally(tally):
    """`--tally`'s lines: each operation's counts, and what Julia said where the driver refused."""
    out = []
    for op in sorted(tally):
        c = tally[op]
        refused = sum(c["refused"].values())
        total = c["agree"] + c["differ"] + c["slow"] + refused
        julia = ", ".join(f"{w} {k}" for w, k in sorted(c["refused"].items(), key=lambda wk: (-wk[1], wk[0])))
        out.append(f"  {op} {total}: {c['agree']} agree, {c['differ']} differ"
                   + (f", {c['slow']} too slow" if c["slow"] else "")
                   + f", {refused} refused" + (f" (Julia: {julia})" if julia else ""))
    return out


def show_refusals(tally, word):
    """`--refusals`' lines: each refused case whose Julia answer starts with `word` (`all` for any), by
    operation, decoded by `DECODERS` where the operation has one, else as its operation line."""
    out = []
    for op in sorted(tally):
        for want, args in tally[op].get("cases", []):
            first = (want.split() or [""])[0]
            if word != "all" and first != word:
                continue
            decode = DECODERS.get(op)
            out.append(f"  {op} (Julia: {want[:40]}): " + (decode(args) if decode else line(op, args)))
    return out


# ---- Decoders, for `--refusals`: a case's operands as the oracle reads them, written in Julia's syntax
# without its normalization, so a refusal's shape shows (#1788).

# `types.jl`'s leaves and bound codes, by the same numbers.
OPEN_LEAVES = ["Int64", "Int8", "Float64", "Bool", "Nothing", "Real", "Integer", "Signed", "Any", "Union{}",
               "Number", "DataType", "Union", "UnionAll", "Core.TypeEq", "Core.TypeofBottom"]
OPEN_BOUNDS = {1: "<:Integer", 2: ">:Integer", 3: "==Int64", 4: "<:Union{Int64, Float64}",
               5: "<:Union{DataType, UnionAll}", 6: "<:Union{Int64, Bool, Float64}"}


def oracle_bytes(args):
    """The operand's bytes as `types.jl`'s `prog_bytes` reads its hex: an odd count read as if led by 0."""
    h = line("", args).split()[0] if args else ""
    return bytes.fromhex("0" + h if len(h) % 2 else h)


def show_open_body(bs, names):
    """`types.jl`'s `open_body`, writing what it builds: `names` for the run's binders; None where the
    oracle reads no type."""
    os_, inner = [], []
    for b in bs:
        kind, m = b // 16, b % 16
        if b < 16:
            os_.append(OPEN_LEAVES[b])
        elif b == 66:
            os_.append("UnitRange{Int64}")
        elif 80 <= b < 80 + len(names):
            os_.append(names[b - 80])
        elif 112 <= b <= 118:
            inner.append((f"U{len(inner) + 1}", OPEN_BOUNDS.get(b - 112, "")))
        elif b == 79:
            if inner:
                os_.append(inner[-1][0])
        elif b == 127:
            if inner and os_:
                v, bound = inner.pop()
                os_.append(f"({os_.pop()} where {v}{bound})")
        elif b in (96, 64):
            if not os_:
                return None
            os_.append(("AbstractVector{%s}" if b == 96 else "Type{%s}") % os_.pop())
        elif kind == 1 and 2 <= m <= 4:
            if len(os_) >= m:
                xs = os_[-m:]
                del os_[-m:]
                os_.append("Union{" + ", ".join(xs) + "}")
        elif kind == 2 and m <= 4:
            if len(os_) >= m:
                xs = os_[len(os_) - m:]
                del os_[len(os_) - m:]
                os_.append("Tuple{" + ", ".join(xs) + "}")
        elif kind == 3 and m <= 3:
            if len(os_) >= m + 1:
                xs = os_[len(os_) - m - 1:]
                del os_[len(os_) - m - 1:]
                os_.append("Tuple{" + ", ".join(xs[:m] + [f"Vararg{{{xs[-1]}}}"]) + "}")
    return None if not os_ or inner else os_[-1]


def show_open_side(bs, lo):
    """`types.jl`'s `open_side`: a count of binders (`lo` to 2), their bound codes, and a body."""
    if not bs or not lo <= bs[0] <= 2 or len(bs) < 1 + bs[0]:
        return None
    n = bs[0]
    names = [f"T{k + 1}" for k in range(n)]
    body = show_open_body(bs[1 + n:], names)
    if body is None:
        return None
    wheres = "".join(f" where {names[k]}{OPEN_BOUNDS.get(bs[1 + k], '')}" for k in reversed(range(n)))
    return body + wheres


def show_subopen(args):
    """A `subopen`, `subinner` or `subarm` case: `left <: right`, as `types.jl`'s `subopen_of` reads it."""
    bs = oracle_bytes(args)
    if 0xff not in bs:
        return "error: no 255 between the sides"
    sep = bs.index(0xff)
    a, b = show_open_side(bs[:sep], 1), show_open_side(bs[sep + 1:], 0)
    return f"{a or 'error'}  <:  {b or 'error'}"


DECODERS = {"subopen": show_subopen, "subinner": show_subopen, "subarm": show_subopen}


# The operations whose programs may use what verne doesn't support: `types`, which calls types (#1052).
MAY_REFUSE = {"types"}


def stopped(got, want):
    """Whether a run's answer, its outcome and what it printed in hex, is a refusal after the start of
    Julia's output."""
    outcome, _, out = got.partition(" ")
    return outcome == "Unsupported" and want.partition(" ")[2].startswith(out)


def slow(verdict):
    """Whether a verdict is the driver's running out of time, not a different answer."""
    return verdict is not None and verdict[0] == TOO_SLOW


# How many answers were `refused`, for the summary.
REFUSED = [0]


# ---- Shrinking on the stream

def simpler(a, b):
    """Whether stream `a` is simpler than `b`: shorter, or as long and smaller where they first differ."""
    return (len(a), a) < (len(b), b)


def candidates(stream):
    """Streams a little simpler than `stream`: runs of choices deleted, and single choices made smaller,
    with or without the choices after them."""
    out = []
    for run in (8, 4, 2, 1):
        for at in range(len(stream) - run + 1):
            out.append(stream[:at] + stream[at + run:])
    for at, v in enumerate(stream):
        for smaller in (0, 1, v >> 32, v >> 8, v >> 1, v - 1, v & (v - 1)):
            if 0 <= smaller < v:
                # A smaller choice often makes the next ones mean something else (an edge value in place
                # of a word drawn at random), so also try it with them deleted.
                for drop in (0, 1, 2):
                    out.append(stream[:at] + [smaller] + stream[at + 1 + drop:])
    return list(dict.fromkeys(tuple(s) for s in out))


def shrink(make, fails, stream, rounds=200):
    """The simplest failing stream that greedy steps reach from `stream`. `make` turns a stream into a
    case and the stream it really used, and `fails` says which of a list of cases fail. Each round
    tries every candidate in one batch, so a round is one run of the driver and one of the oracle."""
    for _ in range(rounds):
        tried = [make(list(s)) for s in candidates(stream)]
        verdicts = fails([case for case, _ in tried])
        better = [used for (_, used), bad in zip(tried, verdicts) if bad and simpler(used, stream)]
        if not better:
            break
        stream = min(better, key=lambda s: (len(s), s))
    return stream


# ---- The command

def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("crate", choices=sorted(CRATES))
    ap.add_argument("--fuzz", type=int, default=1000, help="how many cases to generate")
    ap.add_argument("--seed", type=int, default=1)
    ap.add_argument("--only", nargs="*", help="only these operations")
    ap.add_argument("--replay", help="run one case from its stream of choices, in hex")
    ap.add_argument("--save", action="store_true", help="keep shrunk failures as regressions")
    ap.add_argument("--no-build", action="store_true", help="use the driver as it was last built")
    ap.add_argument("--timeout", type=float, default=CHUNK_PATIENCE[0],
                    help=f"seconds for the driver on {CHUNK} cases, before they are rerun one by one")
    ap.add_argument("--case-timeout", type=float, default=CASE_PATIENCE[0],
                    help="seconds for the driver on one case, past which it is reported too slow")
    ap.add_argument("--tally", action="store_true",
                    help="count the generated cases' answers by operation, refusals by Julia's answer")
    ap.add_argument("--refusals", metavar="WORD",
                    help="with the tally, list the refused cases where Julia's answer starts with WORD (all: any)")
    args = ap.parse_args()
    CHUNK_PATIENCE[0], CASE_PATIENCE[0] = args.timeout, args.case_timeout
    spec = CRATES[args.crate]
    ops = args.only or sorted(spec["ops"])

    if not args.no_build:
        built = subprocess.run(["bazel", "build", spec["driver"]], cwd=ROOT, capture_output=True, text=True)
        if built.returncode != 0:
            sys.exit(f"error: building {spec['driver']} failed:\n{built.stderr[-3000:]}")

    def make(stream):
        c = Choices(given=stream)
        case = make_case(spec, ops, c)
        return case, c.made

    def fails(cases):
        # Shrinking a difference keeps to differences: a candidate that is merely slow isn't one.
        return [v is not None and not slow(v) for v in compare(args.crate, cases)]

    if args.replay is not None:
        case, used = make([int(w, 16) for w in args.replay.split()])
        verdict = compare(args.crate, [case])[0]
        print(f"  {line(*case)}\n    stream: {show_stream(used)}")
        if verdict:
            print(f"    driver: {verdict[0]}\n    julia:  {verdict[1]}")
            return 1
        print("    agree")
        return 0

    regressions = ROOT / f"tests/difftest/{args.crate}/regressions.txt"
    old = []
    if regressions.exists():
        for text in regressions.read_text().splitlines():
            words = text.split("#", 1)[0].split()
            if words:
                old.append((words[0], [int(w, 16) for w in words[1:]]))

    rng = random.Random(args.seed)
    new = []
    for _ in range(args.fuzz):
        c = Choices(rng=rng)
        new.append((make_case(spec, ops, c), c.made))

    verdicts = compare(args.crate, old)
    if args.tally or args.refusals:
        TALLY[0] = {}
    verdicts += compare(args.crate, [case for case, _ in new])
    tally, TALLY[0] = TALLY[0], None
    slow_cases = [(case, None) for case, v in zip(old, verdicts[:len(old)]) if slow(v)]
    slow_cases += [(case, stream) for (case, stream), v in zip(new, verdicts[len(old):]) if slow(v)]
    bad_old = [(case, v) for case, v in zip(old, verdicts[:len(old)]) if v and not slow(v)]
    bad_new = [(stream, v) for (_, stream), v in zip(new, verdicts[len(old):]) if v and not slow(v)]
    total = len(old) + len(new)
    print(f"{args.crate}: {len(old)} regressions and {len(new)} generated cases (seed {args.seed}): "
          f"{total - len(bad_old) - len(bad_new) - len(slow_cases)} agree, {len(bad_old) + len(bad_new)} differ"
          + (f", {len(slow_cases)} too slow (over {args.case_timeout:g} s)" if slow_cases else "")
          + (f" ({REFUSED[0]} of those agreeing refused)" if REFUSED[0] else ""))
    if tally is not None:
        print("tally of the generated cases, by operation:")
        print("\n".join(show_tally(tally)))
        if args.refusals:
            print(f"refused cases, Julia: {args.refusals}:")
            print("\n".join(show_refusals(tally, args.refusals)))
    # A slow case is reported as it is: shrinking it would run many more slow candidates (#622).
    for case, stream in slow_cases[:5]:
        print(f"  too slow: {line(*case)}" + (f"\n    stream: {show_stream(stream)}" if stream else ""))
        if args.save and stream:
            regressions.parent.mkdir(parents=True, exist_ok=True)
            with regressions.open("a") as f:
                f.write(f"{line(*case)}  # seed {args.seed}, too slow\n")
    for case, (g, w) in bad_old[:5]:
        print(f"  regression {line(*case)}\n    driver: {g}\n    julia:  {w}")
    seen = set()
    for stream, _ in bad_new[:5]:
        small = shrink(make, fails, stream)
        case, used = make(small)
        text = line(*case)
        if text in seen:
            continue
        seen.add(text)
        g, w = compare(args.crate, [case])[0]
        print(f"  {text}\n    stream: {show_stream(used)}\n    driver: {g}\n    julia:  {w}")
        if args.save:
            regressions.parent.mkdir(parents=True, exist_ok=True)
            with regressions.open("a") as f:
                f.write(f"{text}  # seed {args.seed}\n")
    return 1 if bad_old or bad_new or slow_cases else 0


if __name__ == "__main__":
    sys.exit(main())
