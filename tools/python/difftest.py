#!/usr/bin/env python3
"""difftest's Python side (#1948): the choice streams and cases the generators make, and running a driver
and the Julia oracle. The engine and the command are `tools/typescript/src/difftest.ts`:

    bun tools/typescript/src/difftest.ts nat --fuzz 20000 --seed 7

It asks `difftest_cases.py` for its cases, which makes them here (`Choices`, `make_case`), from the
generators and each crate's operations in `difftest_gens/` (#1768): a module for each crate with what
only its operations reach, and `common.py` with what several do. To add a generator, write it in its
crate's module and add a line to that module's `GENERATORS`; an operation is a line of its `CRATE`.
Every name there is a name here too (`difftest.gen_nat`). `difftest_split.py check` holds the layout.

Cases are made as `crates/rattle/check` makes them (docs/design/testing.md): generators draw from a
stream of choices, and the stream is the case, so the engine shrinks a failure by shrinking its stream.

`run_driver` and `run_julia` stay for `ir_parity.py`, which runs `lower`'s driver and oracle on its own
programs, until it is ported too.
"""

import os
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


if __name__ == "__main__":
    # The command is TypeScript's now (#1948); a caller of the old one is passed on to it.
    os.execvp("bun", ["bun", str(ROOT / "tools/typescript/src/difftest.ts"), *sys.argv[1:]])
