"""Tests of tools/python/typehash_model.py, the type-hash oracle (#1610): it recomputes every value two
recorded rc1 runs printed, and its parts agree with values the Rattle port's tests pin.

    python3 -m unittest discover -s tools/python -p '*_test.py'
"""

import contextlib
import io
import re
import pathlib
import tempfile
import unittest

import typehash_model as tm

ROOT = pathlib.Path(__file__).resolve().parents[2]


class TypehashModelTest(unittest.TestCase):
    def test_recomputes_two_recorded_rc1_runs(self):
        for run in ("rc1-1.txt", "rc1-2.txt"):
            out = io.StringIO()
            with contextlib.redirect_stdout(out):
                bad = tm.check(str(ROOT / "tests" / "typehash" / run))
            self.assertEqual(bad, 0, out.getvalue())
            self.assertIn("89 of 89 values match", out.getvalue())

    def test_parts_agree_with_the_rattle_ports_pins(self):
        # objectid(:a), and objectid(Int64): a name jl_init_types makes, build id 0
        # (crates/verne/base/src/hashing/tests.rt, src/objectid/tests.rt).
        self.assertEqual(tm.symhash("a"), 0x6B037EE92F7ED6B0)
        m = tm.Model({})
        self.assertEqual(m.objectid(tm.INT64), 121901828)
        self.assertEqual(tm.bswap64(0x0102030405060708), 0x0807060504030201)

    def test_the_generated_table_has_the_recorded_build_ids(self):
        # crates/verne/types/src/build_ids.rt (tools/julia/build_ids.jl), against a run recorded apart from it.
        text = (ROOT / "crates" / "verne" / "types" / "src" / "build_ids.rt").read_text()

        def table(name):
            body = re.search(r"pub const " + name + r": \[\w+; \d+\] = \[([^\]]*)\]", text).group(1)
            return [int(x) for x in body.split(",")]

        names_, starts, lens, los = table("MODULE_NAMES"), table("MODULE_STARTS"), table("MODULE_LENS"), table("BUILD_ID_LO")
        ids = {bytes(names_[a:a + n]).decode(): lo for a, n, lo in zip(starts, lens, los)}
        recorded = {}
        for line in (ROOT / "tests" / "typehash" / "rc1-1.txt").read_text().splitlines():
            w = line.split()
            if w[0] == "build_id" and w[1] != "A":
                recorded[w[1]] = int(w[3], 16)
        self.assertEqual(sorted(recorded), ["Base", "Base.Order", "Core", "Main"])
        for name, lo in recorded.items():
            self.assertEqual(ids.get(name), lo, name)
        self.assertEqual(len(ids), len(set(ids.values())))

    def test_a_wrong_build_id_is_caught(self):
        lines = (ROOT / "tests" / "typehash" / "rc1-1.txt").read_text().splitlines()
        broken = [l.replace("0xe2adaf4baf80b00a", "0xe2adaf4baf80b00b") if l.startswith("build_id Core") else l for l in lines]
        with tempfile.TemporaryDirectory() as d:
            tmp = pathlib.Path(d) / "run.txt"
            tmp.write_text("\n".join(broken) + "\n")
            with contextlib.redirect_stdout(io.StringIO()):
                self.assertGreater(tm.check(str(tmp)), 0)


if __name__ == "__main__":
    unittest.main()
