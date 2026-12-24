"""Tests of tools/python/difftest.py's engine: choices, generators and shrinking, with no driver or Julia.

    python3 -m unittest discover -s tools/python -p '*_test.py'
"""

import os
import random
import re
import stat
import tempfile
import time
import unittest

from crate_dirs import crate_dir

import difftest
from difftest import W, Choices, gen_nat, shrink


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
# lower.jl's, is ir_parity.py's, which measures how far the two differ and never requires them equal (#368).
NOT_DIFFTESTED = {"lower": {"premises", "ir"}}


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
        gen = (difftest.ROOT / "tools/python/difftest.py").read_text()
        body = gen[gen.index("def gen_nat"):gen.index("def gen_word")]
        self.assertIn(f"average = {const('LONG_AVERAGE_LIMBS')} if c.draw({const('LONG_ONE_IN') - 1}) == {const('LONG_ONE_IN') - 1} else {const('AVERAGE_LIMBS')}", body)
        self.assertIn(f"while k < {const('MAX_LIMBS')} and more(c, average)", body)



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


if __name__ == "__main__":
    unittest.main()
