"""Tests of tools/python/difftest.py's engine: choices, generators and shrinking, with no driver or Julia.

    python3 -m unittest discover -s tools/python -p '*_test.py'
"""

import os
import inspect
import random
import re
import stat
import sys
import tempfile
import time
import unittest

from crate_dirs import crate_dir

import difftest
import difftest_gens
import difftest_split
from difftest import W, Choices, gen_nat, shrink
from jtree import Leaf, Node, one_line


def nat_from(stream):
    c = Choices(given=stream)
    return gen_nat(c), c.made


class ChoicesTest(unittest.TestCase):
    def test_replay_clamps_and_ends_in_zeros(self):
        c = Choices(given=[5, 9])
        self.assertEqual([c.draw(7), c.draw(3), c.draw(3)], [5, 3, 0])
        self.assertEqual(c.made, [5, 3, 0])

    def test_random_draws_are_in_bounds_and_reproducible(self):
        a, b = Choices(rng=random.Random(4)), Choices(rng=random.Random(4))
        xs = [a.draw(10) for _ in range(100)]
        self.assertEqual(xs, [b.draw(10) for _ in range(100)])
        self.assertTrue(all(0 <= x <= 10 for x in xs))

    def test_a_stream_gives_back_its_case(self):
        rng = random.Random(1)
        for _ in range(200):
            c = Choices(rng=rng)
            n = gen_nat(c)
            self.assertEqual(nat_from(c.made)[0], n)

    def test_the_empty_stream_is_zero(self):
        self.assertEqual(nat_from([])[0], 0)


class LineTest(unittest.TestCase):
    def test_a_program_keeps_its_leading_zeros(self):
        # #1657: a program is written byte by byte, so a leading `Int64` (byte 0) reaches the driver.
        self.assertEqual(difftest.line("thash", [difftest.Program(b"\x00\x03")]), "thash 0003")
        self.assertEqual(difftest.line("add", [0x1f, 2]), "add 1f 2")

    def test_value_programs_may_start_with_byte_zero(self):
        rng = random.Random(1)
        firsts = {difftest.gen_value_program(Choices(rng=rng))[0] for _ in range(200)}
        self.assertIn(0, firsts)

class ShrinkTest(unittest.TestCase):
    def shrink_nat(self, bad, seed=1):
        """The shrunk number, from the first generated one for which `bad` holds."""
        rng = random.Random(seed)
        while True:
            c = Choices(rng=rng)
            if bad(gen_nat(c)):
                break
        small = shrink(nat_from, lambda ns: [bad(n) for n in ns], c.made)
        return nat_from(small)[0]

    def test_shrinks_to_the_least_of_two_limbs(self):
        # The least natural of two limbs is 2^64: limbs 0 and 1, both edge values.
        self.assertEqual(self.shrink_nat(lambda n: n >= W), W)

    def test_shrinks_a_bound_to_an_edge(self):
        # The first edge value above 1000 is 2^64 - 1, which takes fewer choices than 1001.
        self.assertEqual(self.shrink_nat(lambda n: n > 1000), W - 1)

    def test_finds_a_planted_carry_bug(self):
        # Multiplication that drops the carry out of the low limb: the least case has a product of
        # two limbs.
        def wrong(a, b):
            low = (a % W) * (b % W)
            return a * b - (low >> 64 << 64) if a < W and b < W else a * b

        def make(stream):
            c = Choices(given=stream)
            a, b = gen_nat(c), gen_nat(c)
            return (a, b), c.made

        def fails(cases):
            return [wrong(a, b) != a * b for a, b in cases]

        rng = random.Random(3)
        while True:
            c = Choices(rng=rng)
            a, b = gen_nat(c), gen_nat(c)
            if fails([(a, b)])[0]:
                break
        (a, b), _ = make(shrink(make, fails, c.made))
        self.assertTrue(fails([(a, b)])[0])
        self.assertLess(a, W)
        self.assertLess(b, W)
        # The simplest edge values whose product carries: 2, then 2^64 - 1.
        self.assertEqual((a, b), (2, W - 1))

    def test_a_passing_stream_is_left_alone(self):
        stream = [0, 1, 3, 0]
        self.assertEqual(shrink(nat_from, lambda ns: [False] * len(ns), stream), stream)


# Driver operations that difftest.py doesn't run. `lower`'s `premises` checks Verne's own state, with no
# Julia oracle: the load checks of the store premises on what a program leaves (#1313). Its `ir`, with
# lower.jl's, is ir_parity.py's, which measures how far the two differ and never requires them equal (#368). `unicode`'s
# `runs` is tools/shell/unicode_check.sh's, which compares every code point (#1452).
NOT_DIFFTESTED = {"lower": {"premises", "ir"}, "unicode": {"runs"}, "ir": {"wire"}}


class TablesTest(unittest.TestCase):
    """The operation tables of each crate, and the edge values, are written in several places: they must agree."""

    def test_operation_tables_agree(self):
        for crate, spec in difftest.CRATES.items():
            julia = (difftest.ROOT / f"tools/julia/difftest/{crate}.jl").read_text()
            julia_ops = set(re.findall(r'^\s*"(\w+)" =>', julia, re.M)) - NOT_DIFFTESTED.get(crate, set())
            driver = (difftest.ROOT / spec["driver"].split(":")[0].lstrip("/") / "src/main.rt").read_text()
            driver_ops = set(re.findall(r'op == b"(\w+)"', driver)) - NOT_DIFFTESTED.get(crate, set())
            self.assertEqual(set(spec["ops"]), julia_ops, f"{crate}: difftest.py and {crate}.jl")
            self.assertEqual(set(spec["ops"]), driver_ops, f"{crate}: difftest.py and the driver")

    def test_edges_and_limit_match_check(self):
        source = (crate_dir("check") / "src/lib.rt").read_text()
        block = source[source.index("const EDGES"):]
        block = block[block.index("= [") + 3:block.index("];")]
        edges = [int(v.replace("_", ""), 0) for v in re.findall(r"0x[0-9a-f_]+|\d+", block)]
        self.assertEqual(edges, difftest.EDGES)
        limit = int(re.search(r"const LIMIT: usize = (\d+);", source).group(1))
        self.assertEqual(limit, Choices.LIMIT)

    def test_nat_mix_matches_nat_testing(self):
        """gen_nat draws the same mix as crates/nat/testing's nats(), so laws and difftest test the same
        numbers."""
        source = (crate_dir("nat") / "testing/src/lib.rt").read_text()
        const = lambda name: int(re.search(rf"pub const {name}: \w+ = (\d+);", source).group(1))
        body = inspect.getsource(difftest.gen_nat)
        self.assertIn(f"average = {const('LONG_AVERAGE_LIMBS')} if c.draw({const('LONG_ONE_IN') - 1}) == {const('LONG_ONE_IN') - 1} else {const('AVERAGE_LIMBS')}", body)
        self.assertIn(f"while k < {const('MAX_LIMBS')} and more(c, average)", body)



class LayoutTest(unittest.TestCase):
    """difftest_gens' layout (#1768; tools/python/difftest_split.py): a crate's module uses its own
    names and common's, and each table has one entry a line."""

    def test_the_layout_holds(self):
        self.assertEqual(difftest_split.check(difftest_split.Layout()), [])

    def test_every_crate_is_a_module_and_every_operand_a_generator(self):
        self.assertEqual(list(difftest.CRATES), difftest_gens.MODULES[1:])
        for crate, spec in difftest.CRATES.items():
            for op, operands in spec["ops"].items():
                for name in operands:
                    self.assertIn(name, difftest.GENERATORS, f"{crate}'s {op}")


class ProgramsTest(unittest.TestCase):
    """What the generators that build trees (#746) promise of their programs, read off the trees."""

    def trees(self, name, count=1500):
        # A generator prints through its own module's `source` (difftest_gens, #1768): each is patched.
        made, printer = [], difftest.source
        modules = [m for m in (sys.modules[f"difftest_gens.{n}"] for n in difftest_gens.MODULES) if hasattr(m, "source")]
        for module in modules:
            module.source = lambda tree, *draw: (made.append(tree) if draw else None, printer(tree, *draw))[1]
        try:
            rng = random.Random(1)
            for _ in range(count):
                difftest.GENERATORS[name](Choices(rng=rng))
        finally:
            for module in modules:
                module.source = printer
        self.assertEqual(len(made), count)
        return made

    def nodes(self, tree):
        if isinstance(tree, Node):
            yield tree
            for c in tree.children:
                yield from self.nodes(c)

    def names(self, tree):
        """The text of each name in a tree."""
        if isinstance(tree, Leaf):
            return {tree.text} if tree.kind == "Identifier" else set()
        return set().union(*(self.names(c) for c in tree.children))

    def parameter(self, tree):
        """A parameter's name, under its default, `...` and annotation."""
        while isinstance(tree, Node):
            tree = tree.children[0]
        return tree.text

    def definitions(self, tree):
        """Each definition's name, and its parts: each default with the parameters before it, which it
        can read, and the body's parts with all of them."""
        for d in self.nodes(tree):
            if d.head in ("function", "function-="):
                name, *params = d.children[0].children
                named = [self.parameter(p) for p in params]
                parts = [(p.children[1], named[:i]) for i, p in enumerate(params) if isinstance(p, Node) and p.head == "="]
                yield name.text, parts + [(b, named) for b in d.children[1:]]

    def test_no_definition_recurses(self):
        """No call can come back to its caller, through any of the definitions of each name. Every
        mention of a function counts, since a local can hold it (#745), but where a parameter hides it."""
        for tree in self.trees("defrun"):
            edges = {}
            for name, parts in self.definitions(tree):
                found = edges.setdefault(name, set())
                for part, params in parts:
                    found.update((self.names(part) - set(params)) & {"f", "g", "h"})
            for start in edges:
                seen, todo = set(), list(edges[start])
                while todo:
                    x = todo.pop()
                    self.assertNotEqual(x, start, one_line(tree))
                    if x not in seen:
                        seen.add(x)
                        todo.extend(edges.get(x, ()))

    def test_no_call_of_a_hidden_function(self):
        """No body or default calls a function whose name one of its parameters has: it would call the
        parameter's value."""
        for tree in self.trees("defrun"):
            for _, parts in self.definitions(tree):
                for part, params in parts:
                    called = {n.children[0].text for n in self.nodes(part) if n.head == "call"}
                    self.assertFalse(called & set(params), one_line(tree))

    def test_defaults(self):
        """Each kind of default that #745 fixed is made."""
        kinds = dict.fromkeys(("both parameters", "reads its own global", "assigns a parameter", "calls its own name"), 0)
        for tree in self.trees("defrun"):
            for d in self.nodes(tree):
                if d.head in ("function", "function-="):
                    defaults = [p for p in d.children[0].children[1:] if isinstance(p, Node) and p.head == "="]
                    kinds["both parameters"] += len(defaults) == 2
                    for p in defaults:
                        name, made = self.parameter(p), p.children[1]
                        kinds["reads its own global"] += isinstance(made, Leaf) and made.text == name
                        kinds["assigns a parameter"] += isinstance(made, Node) and made.head == "block-p"
                        kinds["calls its own name"] += isinstance(made, Node) and made.head == "call" and made.children[0].text == name
        for kind, count in kinds.items():
            self.assertGreater(count, 10, kind)

    def test_calls_through_a_local(self):
        """Each kind of call through a local that #745 needs is made, and each annotation of #764's."""
        kinds = dict.fromkeys(("in a body", "in a let", "undefined", "an argument assigns it", "own name"), 0)
        for tree in self.trees("defrun"):
            for n in self.nodes(tree):
                if n.head in ("function", "let"):
                    made = n.children[1].children[-1]
                    if isinstance(made, Node) and made.head == "call" and made.children[0].text == "t":
                        kinds["in a let" if n.head == "let" else "in a body"] += 1
                        kinds["undefined"] += isinstance(n.children[1].children[0].children[0], Leaf)
                        kinds["an argument assigns it"] += any(
                            isinstance(a, Node) and a.head == "block-p" and a.children[0].children[0].text == "t"
                            for a in made.children[1:])
                if n.head in ("function", "function-="):
                    sig = n.children[0].children
                    kinds["own name"] += sig[0].text in {self.parameter(p) for p in sig[1:]}
        for kind, count in kinds.items():
            self.assertGreater(count, 20, kind)

    def test_every_while_is_bounded(self):
        """A loop's counter is the root of its condition, or under its `&&`, and is reset just before."""
        loops = 0
        for tree in self.trees("m5run"):
            above = {id(c): (t, i) for t in self.nodes(tree) for i, c in enumerate(t.children)}
            flat = [s for line in tree.children
                    for s in (line.children if isinstance(line, Node) and line.head == "toplevel-;" else (line,))]
            for loop in self.nodes(tree):
                if loop.head != "while":
                    continue
                loops += 1
                bound = loop.children[0].children[0] if loop.children[0].head == "&&" else loop.children[0]
                k = bound.children[0].children[0].text
                self.assertRegex(k, "^k[1-3]$")
                count = f"(call-i (= {k} (call-i {k} + 1)) <= 3)"
                self.assertEqual(bound, difftest.template(count).fill())
                parent, i = above[id(loop)]
                row = flat if parent.head.startswith("toplevel") else parent.children
                i = next(j for j, s in enumerate(row) if s is loop)
                self.assertEqual(row[i - 1], difftest.template(f"(= {k} 0)").fill())
                # Nothing in the body sets the counter.
                self.assertNotIn(k, [n.children[0].text for n in self.nodes(loop.children[1])
                                     if n.head in ("=", "op=") and isinstance(n.children[0], Leaf)])
        self.assertGreater(loops, 300)

    def test_comparisons_chain(self):
        """Chains grow past three operands, every comparison a generator has is found inside one, and no
        tuple is in one: M5 compares tuples only for equality."""
        for name in ("m4prog", "m5run"):
            chains = [n for tree in self.trees(name) for n in self.nodes(tree) if n.head == "comparison"]
            lengths = [len(n.children) // 2 + 1 for n in chains]
            self.assertGreater(sum(k >= 4 for k in lengths), 100, name)
            self.assertGreater(max(lengths), 5, name)
            inside = {op.text for n in chains for op in n.children[1::2]}
            self.assertEqual(inside, set(difftest.OPERATORS[name]) & difftest.COMPARISON, name)
            for n in chains:
                self.assertFalse(any(isinstance(x, Node) and x.head.startswith("tuple") for x in n.children), one_line(n))

    def test_powers(self):
        """`^` and `^=` are made, by no negative literal, which Verne refuses (#940); and the least
        `Int64` is bracketed under one, since `^` binds tighter than its sign."""
        least = 0
        for name in ("m4prog", "m5run"):
            powers = 0
            for tree in self.trees(name):
                for n in self.nodes(tree):
                    if n.head in ("call-i", "op=") and n.children[1].text == "^":
                        powers += 1
                        right = n.children[2]
                        self.assertFalse(isinstance(right, Leaf) and right.text.startswith("-"), one_line(n))
                        self.assertFalse(isinstance(right, Node) and right.head in ("call-pre", "block-p"), one_line(n))
                        if isinstance(n.children[0], Leaf) and n.children[0].text == "-9223372036854775808":
                            least += 1
                            self.assertTrue(difftest.source(n).startswith("(-9223372036854775808) ^ "))
            self.assertGreater(powers, 100, name)
        self.assertGreater(least, 0)

    def test_a_calls_keyword_names_are_distinct(self):
        """M4's calls name each keyword once: a repeated one is an error in Julia's lowering."""
        for tree in self.trees("m4prog"):
            for n in self.nodes(tree):
                if n.head in ("call", "call-pre"):
                    names = [a.children[0].text for a in n.children[1:] if difftest.assigns(a)]
                    self.assertEqual(len(names), len(set(names)), one_line(n))

    def test_def_forms_are_typed(self):
        """Every form and annotation of `gen_def_run_program` names sorts that have values."""
        sorts = set(difftest.DEF_VALUES)
        for sort, forms in difftest.DEF_FORMS.items():
            self.assertIn(sort, sorts)
            for f in forms:
                self.assertLessEqual({h.sort for h in difftest.template(f).holes}, sorts, f)
        for text, takes in difftest.DEF_ANNOTATIONS:
            self.assertEqual([h.name for h in difftest.template(text).holes], ["p"])
            self.assertLessEqual(set(takes), sorts)
        for _, takes, gives in difftest.DEF_HELD:
            self.assertLessEqual({*takes, gives}, sorts)

    def test_the_empty_stream_is_a_program(self):
        """Shrinking ends at zeros, so every generator must take them."""
        for name in ("m4prog", "m5run", "defrun"):
            c = Choices(given=[])
            self.assertGreater(difftest.GENERATORS[name](c), 0)
            self.assertLess(len(c.made), 40, name)


class TimeLimitTest(unittest.TestCase):
    """A slow case is answered as too slow, and the rest of its chunk still answered (#622)."""

    def test_a_slow_case_is_set_apart(self):
        with tempfile.TemporaryDirectory() as d:
            fake = os.path.join(d, "driver")
            with open(fake, "w") as f:
                f.write("#!/bin/sh\nwhile read -r op x; do\n"
                        "  if [ \"$op\" = slow ]; then sleep 30; fi\n  echo \"$op $x\"\ndone\n")
            os.chmod(fake, os.stat(fake).st_mode | stat.S_IEXEC)
            difftest.CRATES["fake"] = {"binary": fake}
            saved = difftest.CHUNK_PATIENCE[0], difftest.CASE_PATIENCE[0], difftest.CHUNK
            difftest.CHUNK_PATIENCE[0], difftest.CASE_PATIENCE[0], difftest.CHUNK = 2.0, 1.0, 3
            try:
                lines = ["a 1", "b 2", "slow 3", "c 4", "d 5"]
                start = time.monotonic()
                got = difftest.run_driver("fake", lines)
                self.assertEqual(got, ["a 1", "b 2", difftest.TOO_SLOW, "c 4", "d 5"])
                self.assertLess(time.monotonic() - start, 20)
                self.assertTrue(difftest.slow((difftest.TOO_SLOW, "x")))
                self.assertFalse(difftest.slow(("1", "2")))
                self.assertFalse(difftest.slow(None))
            finally:
                difftest.CHUNK_PATIENCE[0], difftest.CASE_PATIENCE[0], difftest.CHUNK = saved
                del difftest.CRATES["fake"]


class RefusalTest(unittest.TestCase):
    def verdicts(self, op, got, want):
        """`compare`'s verdict on one case, the driver and Julia faked."""
        saved = difftest.run_driver, difftest.run_julia
        difftest.run_driver, difftest.run_julia = (lambda crate, lines: [got]), (lambda crate, lines: [want])
        try:
            return difftest.compare("lower", [(op, (1,))])[0]
        finally:
            difftest.run_driver, difftest.run_julia = saved

    def test_a_type_program_may_be_refused_after_the_same_output(self):
        self.assertIsNone(self.verdicts("types", "Unsupported 41", "Int64 4142"))
        self.assertIsNotNone(self.verdicts("types", "Unsupported 43", "Int64 4142"))
        self.assertIsNotNone(self.verdicts("types", "MethodError 41", "Int64 4142"))

    def test_other_operations_may_not(self):
        self.assertIsNotNone(self.verdicts("run", "Unsupported 41", "Int64 4142"))
        self.assertIsNone(self.verdicts("run", "refused", "Int64 4142"))


class TallyTest(unittest.TestCase):
    def test_counts_by_operation_and_refusals_by_julia(self):
        """`--tally`'s counts (#1679): the faked driver's and Julia's answers go to their operation's line."""
        cases = [("sub", (1,)), ("sub", (2,)), ("sub", (3,)), ("sub", (4,)), ("meet", (5,))]
        got = ["yes", "refused", "refused", "no", "refused"]
        want = ["yes", "yes", "no", "yes", "Int64 1"]
        saved = difftest.run_driver, difftest.run_julia
        difftest.run_driver, difftest.run_julia = (lambda crate, lines: got), (lambda crate, lines: want)
        difftest.TALLY[0] = {}
        try:
            difftest.compare("types", cases)
            lines = difftest.show_tally(difftest.TALLY[0])
        finally:
            difftest.run_driver, difftest.run_julia = saved
            difftest.TALLY[0] = None
        self.assertEqual(lines, [
            "  meet 1: 0 agree, 0 differ, 1 refused (Julia: Int64 1)",
            "  sub 4: 1 agree, 1 differ, 2 refused (Julia: no 1, yes 1)",
        ])

    def test_off_by_default(self):
        self.assertIsNone(difftest.TALLY[0])


class RefusalsTest(unittest.TestCase):
    def test_lists_refusals_by_julia_answer(self):
        """`--refusals` (#1788): the refused cases whose Julia answer is the word, decoded where it can be."""
        sub = bytes([1, 0, 80, 0xff, 0, 8])  # (T1 where T1) <: Any
        cases = [("subopen", (sub,)), ("sub", (2,)), ("sub", (3,))]
        got = ["refused", "refused", "refused"]
        want = ["yes", "yes", "no"]
        saved = difftest.run_driver, difftest.run_julia
        difftest.run_driver, difftest.run_julia = (lambda crate, lines: got), (lambda crate, lines: want)
        difftest.TALLY[0] = {}
        try:
            difftest.compare("types", cases)
            yes = difftest.show_refusals(difftest.TALLY[0], "yes")
            every = difftest.show_refusals(difftest.TALLY[0], "all")
        finally:
            difftest.run_driver, difftest.run_julia = saved
            difftest.TALLY[0] = None
        self.assertEqual(yes, ["  sub (Julia: yes): sub 2", "  subopen (Julia: yes): T1 where T1  <:  Any"])
        self.assertEqual(len(every), 3)

    def test_decodes_open_sides_as_the_oracle_reads_them(self):
        """`show_subopen` follows `types.jl`'s `open_side`: bounds, inner ∀s, tuples, `Vararg`, an odd hex."""
        # (Tuple{T1, AbstractVector{U1} where U1==Int64} where T1<:Integer) <: (Tuple{Vararg{Any}})
        a = [1, 1, 80, 115, 79, 96, 127, 0x22]
        b = [0, 8, 0x30]
        self.assertEqual(difftest.show_subopen([bytes(a + [0xff] + b)]),
                         "Tuple{T1, (AbstractVector{U1} where U1==Int64)} where T1<:Integer  <:  Tuple{Vararg{Any}}")
        # A leading zero nibble dropped from the hex reads back: 0x0102... as an int.
        self.assertEqual(difftest.show_subopen([int.from_bytes(bytes([1, 0, 80, 0xff, 0, 8]), "big")]),
                         "T1 where T1  <:  Any")
        self.assertEqual(difftest.show_subopen([bytes([1, 0, 80])]), "error: no 255 between the sides")
        # A side the oracle can't read.
        self.assertEqual(difftest.show_subopen([bytes([3, 0xff, 0, 8])]), "error  <:  Any")


if __name__ == "__main__":
    unittest.main()
