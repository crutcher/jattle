"""Tests of tools/python/move_crates.py: paths, labels and relative links after a move (#778).

    python3 -m unittest discover -s tools/python -p '*_test.py'
"""

import pathlib
import unittest

import move_crates as mc

P = pathlib.PurePosixPath
MOVES = {P("crates/check"): P("crates/rattle/check"), P("crates/expect"): P("crates/rattle/expect")}


class RenameTest(unittest.TestCase):
    def test_paths_and_labels_move_and_others_stay(self):
        text = 'deps = ["//crates/check", "//crates/nat:nat"]\nsee crates/check/README.md and crates/checker, tests/crates/check'
        out = mc.rename(text, ["check"], "rattle")
        self.assertIn('"//crates/rattle/check"', out)
        self.assertIn('"//crates/nat:nat"', out)
        self.assertIn("crates/rattle/check/README.md", out)
        self.assertIn("crates/checker", out)
        self.assertIn("tests/crates/check", out)
        self.assertEqual(mc.rename("run bazel-bin/crates/check/driver/x", ["check"], "rattle"), "run bazel-bin/crates/rattle/check/driver/x")


class RelinkTest(unittest.TestCase):
    def test_a_moved_file_links_to_a_flat_crate_and_a_moved_one(self):
        text = "[nat](../nat) and [expect](../expect/README.md#use) and [web](https://x.y/z)"
        out = mc.relink(text, P("crates/check/README.md"), MOVES)
        self.assertEqual(out, "[nat](../../nat) and [expect](../expect/README.md#use) and [web](https://x.y/z)")

    def test_a_flat_file_links_to_a_moved_crate(self):
        out = mc.relink("[check](../check) [docs](../../docs/x.md)", P("crates/nat/README.md"), MOVES)
        self.assertEqual(out, "[check](../rattle/check) [docs](../../docs/x.md)")

    def test_the_root_readme_and_a_trailing_slash(self):
        out = mc.relink("[check](crates/check/) [nat](crates/nat)", P("README.md"), MOVES)
        self.assertEqual(out, "[check](crates/rattle/check/) [nat](crates/nat)")

    def test_a_moved_file_links_to_docs(self):
        out = mc.relink("[testing](../../docs/design/testing.md)", P("crates/check/README.md"), MOVES)
        self.assertEqual(out, "[testing](../../../docs/design/testing.md)")
