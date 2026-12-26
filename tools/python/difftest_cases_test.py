"""Tests of tools/python/difftest_cases.py, the server of difftest's cases (#1948).

    python3 -m unittest discover -s tools/python -p '*_test.py'
"""

import json
import random
import subprocess
import sys
import unittest

import difftest
import difftest_cases
from difftest import CRATES, Choices, line, make_case, show_stream

SERVER = [sys.executable, str(difftest.ROOT / "tools/python/difftest_cases.py")]


def drawn(crate, ops, n, seed):
    """The cases `difftest.py` generates: its own loop, as the server's answers write them."""
    spec, rng, out = CRATES[crate], random.Random(seed), []
    for _ in range(n):
        c = Choices(rng=rng)
        out.append(f"{line(*make_case(spec, sorted(spec['ops']) if ops is None else ops, c))}\t{show_stream(c.made)}")
    return out


def ask(args, text):
    done = subprocess.run(SERVER + args, input=text, capture_output=True, text=True, timeout=600)
    return done.returncode, done.stdout, done.stderr


class ServeTest(unittest.TestCase):
    def test_fuzz_gives_difftests_cases_for_every_crate(self):
        for crate in CRATES:
            for seed in (1, 7):
                spec = CRATES[crate]
                got = difftest_cases.serve(spec, sorted(spec["ops"]), f"fuzz 2000 {seed}")
                self.assertEqual(got, drawn(crate, None, 2000, seed), f"{crate}, seed {seed}")

    def test_make_replays_a_stream_and_clamps_it(self):
        spec = CRATES["lower"]
        ops = sorted(spec["ops"])
        for case in drawn("lower", None, 50, 3):
            text, stream = case.split("\t")
            self.assertEqual(difftest_cases.serve(spec, ops, f"make {stream}"), [case])
        # A choice past its bound is cut to it, and the stream is what was used.
        (first,) = difftest_cases.serve(spec, ops, "make ffff")
        self.assertEqual(first.split("\t")[0].split()[0], ops[-1])
        self.assertTrue(first.split("\t")[1].startswith(format(len(ops) - 1, "x")))

    def test_the_empty_stream_is_a_case(self):
        # Shrinking ends at zeros: the first operation, on a program that every zero choice makes.
        spec = CRATES["lower"]
        ops = sorted(spec["ops"])
        (case,) = difftest_cases.serve(spec, ops, "make")
        text, stream = case.split("\t")
        op, program = text.split()
        self.assertEqual(op, ops[0])
        self.assertTrue(bytes.fromhex(program))
        self.assertEqual(set(stream.split()), {"0"})

    def test_gen_draws_one_generator(self):
        rng, want = random.Random(3), []
        for _ in range(30):
            c = Choices(rng=rng)
            want.append(f"{format(difftest.GENERATORS['word'](c), 'x')}\t{show_stream(c.made)}")
        self.assertEqual(difftest_cases.serve(CRATES["lower"], [], "gen word 30 3"), want)

    def test_ir_gives_ir_paritys_programs(self):
        # ir_parity.py's own loop, before its port to ir_parity.ts (#1967).
        rng, want = random.Random(7), []
        for _ in range(40):
            c = Choices(rng=rng)
            t = difftest.GENERATORS["lowerrun"](c) if c.draw(3) else difftest.GENERATORS["typerun"](c)
            want.append(t.to_bytes((t.bit_length() + 7) // 8, "big").hex())
        got = difftest_cases.serve(CRATES["lower"], [], "ir 40 7")
        self.assertEqual([a.split("\t")[0] for a in got], want)

    def test_a_bad_request_stops_the_server(self):
        with self.assertRaises(SystemExit):
            difftest_cases.serve(CRATES["lower"], ["run"], "mystery 1 2")


class ServerTest(unittest.TestCase):
    def test_crates_lists_drivers_and_sorted_operations(self):
        status, out, _ = ask(["--crates"], "")
        self.assertEqual(status, 0)
        table = json.loads(out)
        self.assertEqual(list(table), list(CRATES))
        for crate, spec in CRATES.items():
            self.assertEqual(table[crate], {"driver": spec["driver"], "binary": spec["binary"],
                                            "ops": sorted(spec["ops"])})

    def test_batches_are_answered_in_order_with_only(self):
        status, out, _ = ask(["lower", "--only", "scopes", "types"], "fuzz 20 7\nmake 1\nend\nfuzz 3 7\nend\n")
        self.assertEqual(status, 0)
        first = drawn("lower", ["scopes", "types"], 20, 7)
        (made,) = difftest_cases.serve(CRATES["lower"], ["scopes", "types"], "make 1")
        self.assertEqual(out, "\n".join(first + [made, "end"] + first[:3] + ["end"]) + "\n")
        self.assertTrue(made.startswith("types "))

    def test_an_unknown_crate_is_a_usage_error(self):
        status, _, err = ask(["nope"], "")
        self.assertEqual(status, 1)
        self.assertIn("usage: difftest_cases.py", err)


if __name__ == "__main__":
    unittest.main()
