#!/usr/bin/env python3
"""The printer's round trip against Julia (#748): trees are generated, printed as source with a drawn
layout (`jtree.source`), parsed by JuliaSyntax (`tools/julia/jtree_parse.jl`), and each tree Julia
gives must be the one printed, leaf kinds and all.

    tools/python/jtree_check.py                     2000 programs, seed 1
    tools/python/jtree_check.py --count 20000 --seed 7

The generated trees cover what the program generators write: literals and names; binary, chained and
prefix calls; comparisons; `&&`, `||` and `?`; calls, of operators by name too, with keyword arguments,
splats and `&x`; tuples; indexing; blocks in brackets; juxtaposition; and as statements, assignments,
destructuring, `op=`, `if`/`elseif`/`else`, `while`, `for` over several iterations, `outer` ones and
patterns, `let`, `local`, `global`, `begin`, and function definitions, their parameters typed, with
defaults and `...`; at the top level, on lines and after `;`. A mismatch prints the tree, the source and what Julia read, and the run fails.
"""
import argparse
import random
import subprocess
import sys

from jtree import Leaf, Node, one_line, source
from toolkit import JULIA, ROOT, julia_version, reference_julia

NAMES = ["a", "b", "x", "y", "z"]
BINARY = ["+", "-", "*", "/", "%", "^", "&", "|", "÷", "⊻", "<<", ">>", ">>>", "//", ":"]
COMPARE = ["==", "!=", "<", "<=", ">", ">=", "===", "!==", "≤", "≠"]


def ident(name):
    return Leaf(name, "Identifier")


class Gen:
    """Random trees, drawn from one stream."""

    def __init__(self, rng):
        self.rng = rng

    def draw(self, top):
        return self.rng.randint(0, top)

    def leaf(self):
        k = self.draw(5)
        if k <= 1:
            return ident(NAMES[self.draw(len(NAMES) - 1)])
        if k == 2:
            return Leaf(str(self.draw(9)), "Integer")
        if k == 3:
            return Leaf("-" + str(1 + self.draw(8)), "Integer")
        if k == 4:
            return Leaf(["1.5", "0.25", "2.0", "-0.0", "1.0e300", "5.0e-5"][self.draw(5)], "Float")
        return Leaf(["true", "false"][self.draw(1)], "Bool")

    def expr(self, depth):
        if depth <= 0:
            return self.leaf()
        k = self.draw(14)
        d = depth - 1
        if k <= 2:
            return self.leaf()
        if k == 11:
            # An operator called by its name: with one argument, `+` and `-` would be prefix calls.
            op = ["+", "-", "*", "|", "%"][self.draw(4)]
            n = 2 + self.draw(1) if op in "+-" else self.draw(3)
            return Node("call", (ident(op),) + tuple(self.expr(d) for _ in range(n)))
        if k == 12:
            return Node("block-p", tuple(self.item(d) for _ in range(1 + self.draw(2))))
        if k == 13:
            base = [ident("x"), Node("tuple-p", (self.expr(d), self.expr(d))),
                    Node("call-i", (self.leaf(), ident(":"), self.leaf()))][self.draw(2)]
            # An index is a leaf or a call on leaves: `begin` in one means the first index, not a block.
            index = lambda: Node("call-i", (self.leaf(), ident("-"), self.leaf())) if self.draw(1) else self.leaf()
            return Node("ref", (base,) + tuple(index() for _ in range(1 + self.draw(1))))
        if k == 14:
            return Node("block", tuple(self.item(d) for _ in range(self.draw(2))))
        if k == 3:
            op = BINARY[self.draw(len(BINARY) - 1)]
            return Node("call-i", (self.expr(d), ident(op), self.expr(d)))
        if k == 4:
            op = ["+", "*"][self.draw(1)]
            return Node("call-i", (self.expr(d), ident(op), self.expr(d), self.expr(d)))
        if k == 5:
            x = self.expr(d)
            # A prefix call on a tuple has no source (`-(a, b)` is a call): bracket it as a call's argument.
            if isinstance(x, Node) and x.head.startswith("tuple-p"):
                x = Node("call", (ident("f"), x))
            return Node("call-pre", (ident(["-", "!"][self.draw(1)]), x))
        if k == 6:
            n = 1 + self.draw(1)
            parts = [self.expr(d)]
            for _ in range(n):
                parts += [ident(COMPARE[self.draw(len(COMPARE) - 1)]), self.expr(d)]
            return Node("comparison", tuple(parts)) if n > 1 else Node("call-i", tuple(parts))
        if k == 7:
            return Node(["&&", "||"][self.draw(1)], (self.expr(d), self.expr(d)))
        if k == 8:
            return Node("?", (self.expr(d), self.expr(d), self.expr(d)))
        if k == 9:
            args = [self.expr(d) for _ in range(self.draw(2))]
            if self.draw(3) == 0:
                args.insert(self.draw(len(args)), Node("=", (ident("k"), self.expr(d))))
            if self.draw(5) == 0:
                args.insert(self.draw(len(args)), Node("&", (ident("x"),)))
            if self.draw(4) == 0:
                args.append(Node("...", (self.expr(d),)))
            if self.draw(3) == 0:
                args.append(Node("parameters", ((), (Node("=", (ident("k"), self.expr(d))),),
                                                (ident("x"), Node("=", (ident("y"), self.expr(d)))))[self.draw(2)]))
            return Node("call", (ident(["f", "g"][self.draw(1)]),) + tuple(args))
        n = self.draw(2)
        items = tuple(self.expr(d) for _ in range(n))
        if n == 1:
            return Node("tuple-p-,", items)
        if self.draw(3) == 0:
            # Juxtaposition: a number before a name (some that would join it, as `0x` and `3e`) or any
            # expression, bracketed where it needs to be.
            name = (NAMES + ["e", "f", "e1", "xx"])[self.draw(len(NAMES) + 3)]
            return Node("juxtapose", (Leaf(str(self.draw(9)), "Integer"), ident(name) if self.draw(1) else self.expr(d)))
        return Node("tuple-p", items)

    def item(self, depth):
        """A block's child inside an expression: an expression, or an assignment."""
        return Node("=", (self.name(), self.expr(depth))) if self.draw(3) == 0 else self.expr(depth)

    def name(self):
        return ident(NAMES[self.draw(len(NAMES) - 1)])

    def pattern(self):
        """What a destructuring assigns to: names, or names and a nested pattern."""
        inner = [self.name(), Node("tuple-p", (self.name(), self.name())), Node("tuple-p-,", (self.name(),))]
        return Node("tuple", (self.name(), inner[self.draw(2)]))

    def block(self, depth):
        return Node("block", tuple(self.stmt(depth) for _ in range(self.draw(3))))

    def iteration(self):
        var = [self.name(), Node("outer", (self.name(),)), Node("tuple-p", (self.name(), self.name()))][self.draw(2)]
        over = [Node("call-i", (Leaf("1", "Integer"), ident(":"), Leaf(str(self.draw(5)), "Integer"))), self.expr(2)]
        return Node("in", (var, over[self.draw(1)]))

    def parameter(self):
        types = [ident("Int"), Node("curly", (ident("Union"), ident("Int"), ident("Bool")))]
        p = self.name()
        if self.draw(1):
            p = Node("::-i", (p, types[self.draw(1)]))
        return Node("=", (p, self.expr(1))) if self.draw(3) == 0 else p

    def definition(self, depth):
        params = [self.parameter() for _ in range(self.draw(2))]
        if self.draw(3) == 0:
            params.append(Node("...", (self.name() if self.draw(1) else Node("::-i", (self.name(), ident("Int"))),)))
        sig = Node("call", (ident(["f", "g"][self.draw(1)]),) + tuple(params))
        if self.draw(1):
            return Node("function-=", (sig, self.expr(2)))
        body = self.block(depth)
        return Node("function", (sig, Node("block", body.children + (Node("return", (self.expr(2),)),))))

    def stmt(self, depth):
        k = self.draw(11)
        d = depth - 1
        if k == 0 or depth <= 0:
            return Node("=", (ident(NAMES[self.draw(len(NAMES) - 1)]), self.expr(2)))
        if k == 8:
            return Node("=", (self.pattern(), self.expr(2)))
        if k == 9:
            word = ["local", "global"][self.draw(1)]
            return Node(word, [(self.name(),), (self.name(), self.name()), (Node("=", (self.name(), self.expr(2))),),
                               (Node("=", (self.pattern(), self.expr(2))),)][self.draw(3)])
        if k == 10:
            binds = [self.name() if self.draw(1) else Node("=", (self.name(), self.expr(1))) for _ in range(self.draw(2))]
            return Node("let", (Node("block", tuple(binds)), self.block(d)))
        if k == 11:
            return self.definition(d)
        if k == 1:
            return Node("op=", (ident(NAMES[self.draw(len(NAMES) - 1)]), ident(["+", "-", "*"][self.draw(2)]), self.expr(2)))
        if k == 2:
            parts = [self.item(2), self.block(d)]
            if self.draw(1) == 0:
                parts.append(Node("elseif", (self.item(2), self.block(d))) if self.draw(1) == 0 else self.block(d))
            return Node("if", tuple(parts))
        if k == 3:
            return Node("while", (self.item(2), self.block(d)))
        if k == 4:
            it = Node("iteration", tuple(self.iteration() for _ in range(1 + self.draw(1))))
            return Node("for", (it, self.block(d)))
        if k == 5:
            return self.block(d)
        return self.expr(3)

    def program(self):
        # Each line of the top level, one statement or several after `;`, which the tree shows.
        lines = [[self.stmt(2) for _ in range(1 + (self.draw(3) == 0))] for _ in range(1 + self.draw(2))]
        return Node("toplevel", tuple(x[0] if len(x) == 1 else Node("toplevel-;", tuple(x)) for x in lines))


def main(argv=None):
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--count", type=int, default=2000)
    ap.add_argument("--seed", type=int, default=1)
    args = ap.parse_args(argv)
    want = reference_julia()
    if julia_version() != want:
        sys.exit(f"error: the reference is Julia {want}, and `{JULIA}` is {julia_version()}")
    gen = Gen(random.Random(args.seed))
    cases = []
    for _ in range(args.count):
        tree = gen.program()
        cases.append((tree, source(tree, gen.draw)))
    feed = "".join(src.encode().hex() + "\n" for _, src in cases)
    out = subprocess.run([JULIA, "--startup-file=no", str(ROOT / "tools" / "julia" / "jtree_parse.jl")], input=feed,
                         capture_output=True, text=True, check=True).stdout.splitlines()
    bad = [(t, s, got) for (t, s), got in zip(cases, out) if one_line(t) != got]
    print(f"jtree: {len(cases)} programs (seed {args.seed}): {len(cases) - len(bad)} read back as printed, {len(bad)} differ")
    for t, s, got in sorted(bad, key=lambda b: len(b[1]))[:5]:  # the shortest say most
        print(f"  tree:   {one_line(t)}\n  source: {s!r}\n  julia:  {got}\n")
    return 1 if bad else 0


if __name__ == "__main__":
    sys.exit(main())
