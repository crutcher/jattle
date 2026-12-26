#!/usr/bin/env python3
"""difftest's Python side (#1948): the choice streams and the cases the generators make. The engine and the command are `tools/typescript/src/difftest.ts`:

    bun tools/typescript/src/difftest.ts nat --fuzz 20000 --seed 7

It asks `difftest_cases.py` for its cases, which makes them here (`Choices`, `make_case`), from the
generators and each crate's operations in `difftest_gens/` (#1768): a module for each crate with what
only its operations reach, and `common.py` with what several do. To add a generator, write it in its
crate's module and add a line to that module's `GENERATORS`; an operation is a line of its `CRATE`.
Every name there is a name here too (`difftest.gen_nat`). `difftest_split.py check` holds the layout.

Cases are made as `crates/rattle/check` makes them (docs/design/testing.md): generators draw from a
stream of choices, and the stream is the case, so the engine shrinks a failure by shrinking its stream.

The driver and the oracle are run from TypeScript (`difftest.ts`, and `ir_parity.ts`, #1967).
"""

import os
import sys

from toolkit import ROOT
from crate_dirs import crate_path
from jtree import COMPARISON, PREFIX, Node, atom, source, template
from difftest_gens import *  # noqa: F401,F403
from difftest_gens import CRATES, GENERATORS  # noqa: F401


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


def line(op, args):
    """An operation line, as the driver and Julia read it: each operand in hex, a program's (bytes) two
    digits a byte, so its leading zeros stay. Here since ast.py, where the split had put it, went (#1990)."""
    return " ".join([op] + [a.hex() if isinstance(a, bytes) else format(a, "x") for a in args])


def show_stream(stream):
    return " ".join(format(v, "x") for v in stream)


if __name__ == "__main__":
    # The command is TypeScript's now (#1948); a caller of the old one is passed on to it.
    os.execvp("bun", ["bun", str(ROOT / "tools/typescript/src/difftest.ts"), *sys.argv[1:]])
