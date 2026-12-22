"""Tests for fix_dev.py: reading the errors, and adding imports to a header."""

import os
import tempfile
import unittest

import fix_dev as fi

OUTPUT = """\x1b[31merror\x1b[0m: `false` is not in scope: add `from std.Bool use false`, or add `false` to a list of names from `std.Bool` that is there
  --> crates/x/proofs/A.antt:12:5
error: `⊎` is not in scope; it is a name part of the operator `◌⊎◌`, which module `std.Logic` has but no `use` line brings in: add `from std.Logic use ◌⊎◌`
   --> crates/x/proofs/A.antt:20:9
error: `suc` is applied to arguments in a pattern, but no constructor `suc` is in scope: add `from Prim.Native.Nat use suc` (module …)
   --> crates/x/specs/B.antt:3:1
error: `false` is not in scope: add `from std.Bool use false`
  --> crates/x/proofs/A.antt:30:5
error: as printed, the two types differ
  --> crates/x/proofs/A.antt:40:1
"""


class Wanted(unittest.TestCase):
    def test_reads_each_suggestion_once_with_its_file(self):
        self.assertEqual(fi.wanted(OUTPUT), [
            ("crates/x/proofs/A.antt", "std.Bool", "false"),
            ("crates/x/proofs/A.antt", "std.Logic", "◌⊎◌"),
            ("crates/x/specs/B.antt", "Prim.Native.Nat", "suc"),
        ])


class AddImport(unittest.TestCase):
    def test_extends_a_one_line_import_of_the_module(self):
        lines = ["from std.Bool use true", "", "f : Bool"]
        self.assertEqual(fi.add_import(lines, "std.Bool", "false"), ["from std.Bool use true, false", "", "f : Bool"])

    def test_inserts_after_the_last_import_and_its_continuation(self):
        lines = ["-- A file.", "from A use x", "from B use", "    y, z", "", "f : T"]
        self.assertEqual(fi.add_import(lines, "C", "w"),
                         ["-- A file.", "from A use x", "from B use", "    y, z", "from C use w", "", "f : T"])

    def test_inserts_after_a_mod_line_with_no_import(self):
        lines = ["from RattleGenerated.Prelude use ThisTarget", "mod P ⦃this_target : ThisTarget⦄ where", "", "x = 1"]
        out = fi.add_import(lines, "std.Bool", "true")
        self.assertEqual(out[2], "from std.Bool use true")

    def test_leaves_a_name_already_imported(self):
        lines = ["from std.Bool use true, false", "f : Bool"]
        self.assertEqual(fi.add_import(lines, "std.Bool", "false"), lines)

    def test_does_not_extend_a_continued_import(self):
        lines = ["from M use", "    a, b", "x = 1"]
        self.assertEqual(fi.add_import(lines, "M", "c"), ["from M use", "    a, b", "from M use c", "x = 1"])


class Apply(unittest.TestCase):
    def test_writes_the_file_and_reports_it(self):
        with tempfile.TemporaryDirectory() as d:
            path = os.path.join(d, "A.antt")
            with open(path, "w", encoding="utf-8") as f:
                f.write("from std.Bool use true\n\nf : Bool\n")
            done = fi.apply([(path, "std.Bool", "false"), (path, "std.Logic", "◌⊎◌")])
            with open(path, encoding="utf-8") as f:
                text = f.read()
            self.assertEqual(text, "from std.Bool use true, false\nfrom std.Logic use ◌⊎◌\n\nf : Bool\n")
            self.assertEqual(len(done), 2)

    def test_dry_run_changes_nothing(self):
        with tempfile.TemporaryDirectory() as d:
            path = os.path.join(d, "A.antt")
            with open(path, "w", encoding="utf-8") as f:
                f.write("x = 1\n")
            fi.apply([(path, "std.Bool", "false")], dry_run=True)
            with open(path, encoding="utf-8") as f:
                self.assertEqual(f.read(), "x = 1\n")


ORDER = """error: `helper` is not in scope: the file declares it further down, at line 7, and a declaration sees only what stands above it or in its `mutual` block
  --> crates/x/specs/A.antt:3:10
"""


class Order(unittest.TestCase):
    def test_reads_the_name_and_both_lines(self):
        self.assertEqual(fi.misordered(ORDER), [("crates/x/specs/A.antt", "helper", 7, 3)])

    def test_moves_the_definition_with_its_comment_above_its_user(self):
        lines = ["from M use x", "", "abbrev pub user : ℕ", "user = helper", "", "-- A helper.",
                 "abbrev pub helper : ℕ", "helper = 1", "", "tail = 2"]
        self.assertEqual(fi.move_up(lines, 7, 4),
                         ["from M use x", "", "-- A helper.", "abbrev pub helper : ℕ", "helper = 1", "",
                          "abbrev pub user : ℕ", "user = helper", "", "tail = 2"])

    def test_leaves_an_indented_definition(self):
        lines = ["user = h", "", "abbrev mutual", "  h : ℕ", "  h = 1"]
        self.assertEqual(fi.move_up(lines, 4, 1), lines)

    def test_leaves_one_already_above(self):
        lines = ["helper = 1", "", "user = helper"]
        self.assertEqual(fi.move_up(lines, 1, 3), lines)

    def test_the_user_inside_a_block_finds_its_top_line(self):
        lines = ["abbrev pub user : ℕ → ℕ", "user zero = helper", "user (suc n) = helper", "", "helper : ℕ", "helper = 1"]
        self.assertEqual(fi.move_up(lines, 5, 3),
                         ["helper : ℕ", "helper = 1", "", "abbrev pub user : ℕ → ℕ", "user zero = helper", "user (suc n) = helper", ""])


if __name__ == "__main__":
    unittest.main()
