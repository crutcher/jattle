"""Tests of tools/python/group_check.py: groups, the order, and exceptions that only shrink (#778).

    python3 -m unittest discover -s tools/python -p '*_test.py'
"""

import pathlib
import unittest

import group_check as gc

README = "# crates\n\n## rattle\n\n| [check](check) | x |\n\n## math\n\n| [nat](nat) | x |\n\n## verne\n\n| [eval](eval/) | x |\n"
P = pathlib.PurePosixPath


class GroupsTest(unittest.TestCase):
    def test_from_the_readme_while_flat_and_from_the_path_once_grouped(self):
        dirs = {"check": P("crates/rattle/check"), "nat": P("crates/math/nat"), "eval": P("crates/eval"), "lost": P("crates/lost")}
        self.assertEqual(gc.groups(dirs, README), {"check": "rattle", "nat": "math", "eval": "verne"})

    def test_a_dependency_on_a_later_group_breaks_the_order(self):
        g = {"check": "rattle", "nat": "math", "eval": "verne"}
        self.assertEqual(gc.order_breaks({"nat": {"check"}, "eval": {"nat"}, "check": set()}, g), [])
        self.assertEqual(gc.order_breaks({"check": {"nat"}, "nat": {"eval"}, "eval": set()}, g), [("check", "nat"), ("nat", "eval")])

    def test_unlisted_breaks_fail_and_listed_ones_that_no_longer_break_fail(self):
        dirs = {"check": P("crates/rattle/check"), "nat": P("crates/nat"), "eval": P("crates/eval")}
        listed = ({("nat", "eval"), ("check", "nat")}, {("nat", "src/lib.rt"), ("check", "README.md")})
        found = gc.problems(dirs, README, {"nat": {"eval"}, "check": set(), "eval": set()},
                            [("nat", "src/lib.rt"), ("nat", "specs/Lib.antt")], listed)
        self.assertIn("exception `dep check nat` no longer breaks the order: remove it", found)
        self.assertIn("nat/specs/Lib.antt: a math crate's file mentions Julia or Verne", found)
        self.assertIn("exception `generic check README.md` no longer mentions Julia or Verne: remove it", found)
        self.assertEqual(len(found), 3)

    def test_a_crate_in_no_group_fails(self):
        found = gc.problems({"lost": P("crates/lost")}, README, {"lost": set()}, [], (set(), set()))
        self.assertEqual(found, ["lost: no group (crates/README.md lists it under none)"])

    def test_the_exceptions_file_is_read(self):
        deps, generic = gc.exceptions("# x\ndep a b # why\ngeneric nat src/lib.rt # why\n\n")
        self.assertEqual((deps, generic), ({("a", "b")}, {("nat", "src/lib.rt")}))
        with self.assertRaises(ValueError):
            gc.exceptions("dep a\n")
