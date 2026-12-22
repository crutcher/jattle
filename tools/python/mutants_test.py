"""Tests of tools/python/mutants.py's mutant maker, with no build.

    python3 -m unittest discover -s tools/python -p '*_test.py'
"""

import unittest

import pathlib
import tempfile

from mutants import all_mutants, code_lines, crate_sources, mutants_of, read_known, stale_known

SOURCE = """\
//! A crate.
use core::marker::Model;

/// Adds one.
pub fn inc(x: u64) -> u64
    requires { x < 10 }
    ensures { result ≡ x + 1 }
{
    // a comment, x < 3
    let y = x + 1;
    total += y;
    y
}

fn short(a: bool) -> bool {
    !a && true
}

#[cfg(test)]
mod tests {
    fn t() {
        assert!(1 < 2);
    }
}
"""


class MutantsTest(unittest.TestCase):
    def test_only_bodies_change(self):
        lines = SOURCE.split("\n")
        changed = {lines[i].strip() for i in code_lines(lines)}
        self.assertEqual(changed, {"let y = x + 1;", "total += y;", "y", "!a && true"})

    def test_one_function(self):
        lines = SOURCE.split("\n")
        self.assertEqual({lines[i].strip() for i in code_lines(lines, "short")}, {"!a && true"})

    def test_operators(self):
        made = {(name, new.strip()) for name, new in mutants_of("    let y = x + 1;")}
        self.assertEqual(made, {("plus-to-minus", "let y = x - 1;"), ("literal-plus-one", "let y = x + 2;")})
        made = {(name, new.strip()) for name, new in mutants_of("    !a && true")}
        self.assertEqual(made, {("and-to-or", "!a || true"), ("drop-not", "a && true"), ("true-to-false", "!a && false")})

    def test_statements_are_deleted_but_not_bindings(self):
        self.assertIn(("delete-statement", "    // total += y;"), mutants_of("    total += y;"))
        self.assertNotIn("delete-statement", [n for n, _ in mutants_of("    let y = x + 1;")])

    def test_shifts_are_not_comparisons(self):
        names = [n for n, _ in mutants_of("    a << b")]
        self.assertEqual(names, ["shl-to-shr"])

    def test_every_mutant_differs(self):
        lines = SOURCE.split("\n")
        for i, _, new in all_mutants(lines):
            self.assertNotEqual(new, lines[i])


class KnownTest(unittest.TestCase):
    def test_reads_operator_line_and_reason(self):
        with tempfile.TemporaryDirectory() as d:
            path = pathlib.Path(d) / "x.txt"
            path.write_text("# a comment\n\nlt-to-le | return a <= b; | reached only when a != b\n")
            self.assertEqual(read_known(path), {("lt-to-le", "return a <= b;"): "reached only when a != b"})

    def test_a_malformed_line_is_an_error(self):
        with tempfile.TemporaryDirectory() as d:
            path = pathlib.Path(d) / "x.txt"
            path.write_text("lt-to-le | return a <= b;\n")
            with self.assertRaises(SystemExit):
                read_known(path)
            path.write_text("no-such-operator | return a <= b; | why\n")
            with self.assertRaises(SystemExit):
                read_known(path)

    def test_stale_entries_are_found(self):
        lines = SOURCE.split("\n")
        known = {("plus-to-minus", "let y = x - 1;"): "fine", ("plus-to-minus", "let z = 9;"): "gone"}
        self.assertEqual(stale_known(known, [lines]), [("plus-to-minus", "let z = 9;")])

    def test_an_entry_matches_in_any_file(self):
        other = "fn f(z: u64) -> u64 {\n    let z = 8 + 1;\n    z\n}".split("\n")
        known = {("plus-to-minus", "let z = 8 - 1;"): "fine", ("plus-to-minus", "let y = x - 1;"): "fine"}
        self.assertEqual(stale_known(known, [SOURCE.split("\n"), other]), [])

    def test_a_crate_is_every_source_but_tests(self):
        with tempfile.TemporaryDirectory() as d:
            src = pathlib.Path(d) / "src"
            (src / "inner").mkdir(parents=True)
            for f in ["lib.rt", "tests.rt", "text.rt", "inner/deep.rt"]:
                (src / f).write_text("")
            self.assertEqual([str(p.relative_to(src)) for p in crate_sources(pathlib.Path(d))],
                             ["inner/deep.rt", "lib.rt", "text.rt"])
            self.assertEqual(crate_sources(pathlib.Path(d), ["text.rt"]), [src / "text.rt"])

    def test_a_missing_file_lists_nothing(self):
        self.assertEqual(read_known(pathlib.Path("/nonexistent/x.txt")), {})


if __name__ == "__main__":
    unittest.main()
