"""Tests of tools/python/mutants.py's mutant maker, with no build.

    python3 -m unittest discover -s tools/python -p '*_test.py'
"""

import argparse
import contextlib
import io
import pathlib
import subprocess
import sys
import tempfile
import unittest
from unittest import mock

import mutants

from mutants import (UNREAD, Known, all_mutants, blob_of, changed_crates, library_dirs, library_of, classify, code_lines, commit_seed,
                     crate_sources, mutants_of, pick, read_known, read_stamp, stale_known, stamp_line)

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

    def test_a_test_attribute_covers_its_item_only(self):
        # lexer's bytes.rt: a `#[cfg(test)] use` near the top hid every function below it, and an inline
        # `#[test]` function was mutated.
        lines = """#[cfg(test)]
use expect::prove_true;

pub fn a(x: u64) -> bool
{
    x < 3
}

#[test]
#[partial]
fn t() {
    prove_true!(a(1) == true);
}

pub fn b(x: u64) -> bool {
    x > 4
}

#[cfg(test)]
mod inline
{
    fn u() {
        let z = 1 + 2;
    }
}

pub fn c(x: u64) -> u64 {
    x + 1
}
""".split("\n")
        self.assertEqual([lines[i].strip() for i in code_lines(lines)], ["x < 3", "x > 4", "x + 1"])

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

    def test_a_changed_line_may_hold_the_separator(self):
        with tempfile.TemporaryDirectory() as d:
            path = pathlib.Path(d) / "x.txt"
            path.write_text("literal-plus-one | f(a | (p == 8), b) | p is never 8\n")
            self.assertEqual(read_known(path), {("literal-plus-one", "f(a | (p == 8), b)"): "p is never 8"})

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

    def test_a_test_module_in_its_own_file_is_left_alone(self):
        # lower's lib.rt declares `#[cfg(test)] mod lower_tests;`: the file's `#[cfg(test)]` is in lib.rt.
        with tempfile.TemporaryDirectory() as d:
            src = pathlib.Path(d) / "src"
            (src / "deep" / "inner_tests").mkdir(parents=True)
            files = {"lib.rt": "mod deep;\n#[cfg(test)]\nmod lower_tests;\nmod plain;\n",
                     "lower_tests.rt": "", "plain.rt": "",
                     "deep.rt": "#[cfg(test)]\n  pub(crate) mod inner_tests;\n",
                     "deep/inner_tests/mod.rt": "", "deep/inner_tests/more.rt": "", "deep/kept.rt": ""}
            for f, text in files.items():
                (src / f).write_text(text)
            self.assertEqual([str(p.relative_to(src)) for p in crate_sources(pathlib.Path(d))],
                             ["deep/kept.rt", "deep.rt", "lib.rt", "plain.rt"])
            # Named, it is mutated still.
            self.assertEqual(crate_sources(pathlib.Path(d), ["lower_tests.rt"]), [src / "lower_tests.rt"])

    def test_a_missing_file_lists_nothing(self):
        self.assertEqual(read_known(pathlib.Path("/nonexistent/x.txt")), {})



class RecordsTest(unittest.TestCase):
    """Per-file records (#1710): tests/mutants/NAME/FILE.txt, each stamped with the commit it ran at."""

    ONE = "pub fn inc(x: u64) -> u64\n{\n    let y = x + 1;\n    y\n}\n"
    TWO = "pub fn dec(x: u64) -> u64\n{\n    let y = x - 1;\n    y\n}\n"

    def scratch(self, d):
        """A root with crate g/c (src/lib.rt and src/inner/two.rt), committed."""
        root = pathlib.Path(d)
        crate = root / "crates/g/c"
        (crate / "src/inner").mkdir(parents=True)
        (crate / "src/lib.rt").write_text(self.ONE)
        (crate / "src/inner/two.rt").write_text(self.TWO)
        (root / "tests/mutants").mkdir(parents=True)
        for command in [["init", "-q"], ["add", "."], ["-c", "user.name=t", "-c", "user.email=t@t", "commit", "-qm", "x"]]:
            subprocess.run(["git", *command], cwd=root, check=True, capture_output=True)
        return root, crate

    def patched(self, root, crate):
        return mock.patch.multiple(mutants, ROOT=root, crate_path=lambda n: "crates/g/c",
                                   library_dirs=lambda: {"c": pathlib.PurePosixPath("crates/g/c")},
                                   label=lambda n: "//crates/g/c:c", crate_tests=lambda n: [])

    def main(self, root, crate, argv, build="survived"):
        """mutants.main() with each mutant's build giving `build`; the build as it is passes."""
        out = io.StringIO()
        builds = iter(["survived"])
        with self.patched(root, crate), mock.patch.object(mutants, "build", lambda *a: next(builds, build)), \
                mock.patch.object(sys, "argv", ["mutants.py", *argv]), contextlib.redirect_stdout(out):
            code = mutants.main()
        return code, out.getvalue()

    def test_the_blob_is_gits(self):
        with tempfile.TemporaryDirectory() as d:
            root, crate = self.scratch(d)
            done = subprocess.run(["git", "hash-object", "crates/g/c/src/lib.rt"], cwd=root, capture_output=True, text=True)
            self.assertEqual(blob_of(crate / "src/lib.rt"), done.stdout.strip())

    def test_a_stamp_reads_back(self):
        with tempfile.TemporaryDirectory() as d:
            path = pathlib.Path(d) / "x.txt"
            counts = {"mutants": 9, "killed": 7, "survived": 1, "timeout": 1}
            path.write_text("# a comment\n" + stamp_line("a" * 40, "b" * 40, counts) + "\n")
            self.assertEqual(read_stamp(path), {"commit": "a" * 40, "blob": "b" * 40, **counts})
            path.write_text("# no stamp\n")
            self.assertIsNone(read_stamp(path))

    def test_an_unread_why_is_refused(self):
        with tempfile.TemporaryDirectory() as d:
            path = pathlib.Path(d) / "x.txt"
            path.write_text(f"lt-to-le | return a <= b; | {UNREAD}\n")
            with self.assertRaises(SystemExit):
                read_known(path)

    def test_an_entry_matches_only_in_its_file(self):
        with tempfile.TemporaryDirectory() as d:
            root, crate = self.scratch(d)
            (root / "tests/mutants/c").mkdir()
            (root / "tests/mutants/c/lib.txt").write_text("plus-to-minus | let y = x - 1; | why\n")
            with self.patched(root, crate):
                known = Known.load("c", crate)
            self.assertTrue(known.lists(crate / "src/lib.rt", "plus-to-minus", "let y = x - 1;"))
            self.assertFalse(known.lists(crate / "src/inner/two.rt", "plus-to-minus", "let y = x - 1;"))
            self.assertEqual(known.path_for(crate / "src/lib.rt"), root / "tests/mutants/c/lib.txt")
            # The crate's one record matches anywhere, as before.
            whole = Known(root / "tests/mutants/c.txt", {("plus-to-minus", "let y = x - 1;"): "why"})
            self.assertTrue(whole.lists(crate / "src/inner/two.rt", "plus-to-minus", "let y = x - 1;"))

    def test_both_kinds_of_record_is_an_error(self):
        with tempfile.TemporaryDirectory() as d:
            root, crate = self.scratch(d)
            (root / "tests/mutants/c").mkdir()
            (root / "tests/mutants/c.txt").write_text("")
            with self.patched(root, crate), self.assertRaises(SystemExit):
                Known.load("c", crate)

    def test_record_stamps_each_file_and_writes_unread_survivors(self):
        with tempfile.TemporaryDirectory() as d:
            root, crate = self.scratch(d)
            # Every mutant survives: lib.rt's two are written UNREAD, and the run isn't done.
            code, out = self.main(root, crate, ["c", "--file", "lib.rt", "--all", "--record"])
            self.assertEqual(code, 1, out)
            path = root / "tests/mutants/c/lib.txt"
            head = subprocess.run(["git", "rev-parse", "HEAD"], cwd=root, capture_output=True, text=True).stdout.strip()
            self.assertEqual(read_stamp(path), {"commit": head, "blob": blob_of(crate / "src/lib.rt"),
                                                "mutants": 2, "killed": 0, "survived": 2, "timeout": 0})
            text = path.read_text()
            self.assertIn(f"plus-to-minus | let y = x - 1; | {UNREAD}", text)
            self.assertFalse((root / "tests/mutants/c/inner/two.txt").exists())
            # --check-known (presubmit) refuses it until it is read.
            code, out = self.main(root, crate, ["c", "--check-known"])
            self.assertEqual(code, 1, out)
            self.assertIn(f"a survivor still {UNREAD}", out)
            path.write_text(text.replace(UNREAD, "the same here"))
            code, out = self.main(root, crate, ["c", "--check-known"])
            self.assertEqual(code, 0, out)

    def test_a_rerun_keeps_whys_and_drops_killed_entries(self):
        with tempfile.TemporaryDirectory() as d:
            root, crate = self.scratch(d)
            path = root / "tests/mutants/c/inner/two.txt"
            path.parent.mkdir(parents=True)
            path.write_text("# kept comment\n# ran at " + "0" * 40 + " (file " + "0" * 40 + "): 1 mutants, 0 killed, 1 survived, 0 timed out\n"
                            "minus-to-plus | let y = x + 1; | a why\nliteral-plus-one | let y = x - 2; | killed now\n")
            # Every mutant is killed now: both entries go, the comment stays, and the stamp is the new run's.
            code, out = self.main(root, crate, ["c", "--file", "inner/two.rt", "--all", "--record"], build="killed")
            self.assertEqual(code, 0, out)
            self.assertEqual(path.read_text().splitlines()[0], "# kept comment")
            self.assertEqual(read_stamp(path)["killed"], 2)
            self.assertNotIn("let y", path.read_text())
            # Every mutant survives: the read entry keeps its why, the other is UNREAD.
            path.write_text("# kept comment\nminus-to-plus | let y = x + 1; | a why\n")
            code, out = self.main(root, crate, ["c", "--file", "inner/two.rt", "--all", "--record"])
            self.assertEqual(code, 1, out)
            lines = path.read_text().splitlines()
            self.assertEqual(lines[2:], ["minus-to-plus | let y = x + 1; | a why", f"literal-plus-one | let y = x - 2; | {UNREAD}"])

    def test_record_refuses_a_file_that_differs_from_the_commit(self):
        with tempfile.TemporaryDirectory() as d:
            root, crate = self.scratch(d)
            (crate / "src/lib.rt").write_text(self.ONE + "\n")
            with self.assertRaises(SystemExit), contextlib.redirect_stderr(io.StringIO()):
                self.main(root, crate, ["c", "--file", "lib.rt", "--all", "--record"])
            with self.assertRaises(SystemExit), contextlib.redirect_stderr(io.StringIO()):
                self.main(root, crate, ["c", "--file", "inner/two.rt", "--count", "3", "--record"])

    def test_check_known_and_coverage_read_the_records(self):
        with tempfile.TemporaryDirectory() as d:
            root, crate = self.scratch(d)
            self.main(root, crate, ["c", "--all", "--record"], build="killed")
            code, out = self.main(root, crate, ["c", "--check-known"])
            self.assertEqual(code, 0, out)
            code, out = self.main(root, crate, ["c", "--coverage"])
            self.assertIn("crates/g/c/src/lib.rt: 2 mutants, current: ran at", out)
            self.assertIn("current records cover 4 of 4 mutants; their runs: 4 killed, 0 survived, 0 timed out, 100.0% killed", out)
            # The file changes: its record is stale, and no longer counted.
            (crate / "src/lib.rt").write_text(self.ONE.replace("x + 1", "x + 2"))
            code, out = self.main(root, crate, ["c", "--coverage"])
            self.assertIn("crates/g/c/src/lib.rt: 2 mutants, stale: ran at", out)
            self.assertIn("cover 2 of 4 mutants", out)
            # A record with no stamp, a record of no file, and an entry that is no longer a mutant fail.
            (root / "tests/mutants/c/lib.txt").write_text("literal-plus-one | let y = x + 2; | gone\n")
            (root / "tests/mutants/c/gone.txt").write_text("")
            code, out = self.main(root, crate, ["c", "--check-known"])
            self.assertEqual(code, 1, out)
            self.assertIn("tests/mutants/c/lib.txt: no stamp", out)
            self.assertIn("tests/mutants/c/lib.txt: no longer a mutant of crates/g/c/src/lib.rt", out)
            self.assertIn("tests/mutants/c/gone.txt: crates/g/c/src/gone.rt isn't one of c's files", out)


class SampleTest(unittest.TestCase):
    """Presubmit's sample (#117): which crates, which mutants, and what fails."""

    DIRS = {"nat": pathlib.PurePosixPath("crates/math/nat"),
            "bigint": pathlib.PurePosixPath("crates/math/bigint"),
            "show": pathlib.PurePosixPath("crates/rattle/show")}

    def test_a_crate_changes_with_any_file_under_it(self):
        paths = ["crates/math/nat/src/lib.rt", "crates/math/nat/laws/src/lib.rt", "crates/rattle/show/README.md",
                 "tools/python/mutants.py"]
        self.assertEqual(changed_crates(paths, self.DIRS), ["nat", "show"])

    def test_a_known_survivors_file_changes_its_crate(self):
        self.assertEqual(changed_crates(["tests/mutants/bigint.txt"], self.DIRS), ["bigint"])
        self.assertEqual(changed_crates(["tests/mutants/nat/inner/div.txt"], self.DIRS), ["nat"])
        self.assertEqual(changed_crates(["tests/mutants/gone.txt", "tests/mutants/README.md"], self.DIRS), [])

    def test_a_prefix_is_not_a_directory(self):
        self.assertEqual(changed_crates(["crates/math/natural/src/lib.rt", "crates/math/nat"], self.DIRS), [])

    def test_a_nested_library_takes_its_own_files(self):
        # #1709: a change under crates/verne/syntax/matchers is syntax_matchers', not syntax's, once the
        # nested library is in the map; the rest of syntax is still syntax's.
        dirs = {"syntax": pathlib.PurePosixPath("crates/verne/syntax"),
                "syntax_matchers": pathlib.PurePosixPath("crates/verne/syntax/matchers")}
        self.assertEqual(changed_crates(["crates/verne/syntax/matchers/src/lib.rt"], dirs), ["syntax_matchers"])
        self.assertEqual(changed_crates(["crates/verne/syntax/src/lib.rt"], dirs), ["syntax"])
        self.assertEqual(changed_crates(["tests/mutants/syntax_matchers.txt"], dirs), ["syntax_matchers"])
        # Without it (no recorded run yet), the crate around it takes the change.
        self.assertEqual(changed_crates(["crates/verne/syntax/matchers/src/lib.rt"], {"syntax": dirs["syntax"]}), ["syntax"])

    def test_a_nested_library_is_found_by_name_or_path(self):
        dirs = library_dirs()
        self.assertEqual(str(dirs["syntax_matchers"]), "crates/verne/syntax/matchers")
        self.assertEqual(library_of("crates/verne/syntax/matchers/", dirs), "syntax_matchers")
        self.assertEqual(library_of("nat", dirs), "nat")
        # A name that several packages share (`laws`) names none of them.
        self.assertNotIn("laws", dirs)

    def test_the_seed_is_the_commits(self):
        self.assertEqual(commit_seed("cba0d8e8" + "0" * 32), 0xcba0d8e8)
        self.assertEqual(commit_seed("cba0d8e8" + "f" * 32), commit_seed("cba0d8e8" + "0" * 32))

    def test_a_sample_is_reproducible_and_in_source_order(self):
        mutants = [(i, "op", str(i)) for i in range(100)]
        a = pick(mutants, 4, 0xcba0d8e8)
        self.assertEqual(a, pick(mutants, 4, 0xcba0d8e8))
        self.assertEqual(len(a), 4)
        self.assertEqual(a, sorted(a))
        self.assertNotEqual(a, pick(mutants, 4, 0xb162dac5))

    def test_a_small_crate_is_sampled_whole(self):
        mutants = [(i, "op", str(i)) for i in range(3)]
        self.assertEqual(pick(mutants, 4, 7), mutants)

    def test_only_an_unlisted_survivor_survives(self):
        self.assertEqual(classify("survived", False), ("survived", False))
        self.assertEqual(classify("survived", True), ("equivalent", False))
        self.assertEqual(classify("killed", True), ("killed", True))
        self.assertEqual(classify("killed", False), ("killed", False))
        self.assertEqual(classify("timeout", True), ("timeout", False))


class SampleChangedTest(unittest.TestCase):
    """`--changed` end to end, in a scratch root, with every build passing: so each mutant survives.
    Crate `one` may have one record for every file; `two` never does, so it is sampled for a kill rate."""

    CRATE = "pub fn inc(x: u64) -> u64\n{\n    let y = x + 1;\n    y\n}\n"

    def run_sample(self, known, records=None, rate_count=2, rate_budget=60, check=None):
        """`records` is {path under tests/mutants/two/: text}; "STAMP" in it is a current stamp of two's lib.rt."""
        with tempfile.TemporaryDirectory() as d:
            root = pathlib.Path(d)
            for name in ["one", "two"]:
                (root / "crates/g" / name / "src").mkdir(parents=True)
                (root / "crates/g" / name / "src/lib.rt").write_text(self.CRATE)
            (root / "tests/mutants").mkdir(parents=True)
            if known is not None:
                (root / "tests/mutants/one.txt").write_text(known)
            stamp = stamp_line("c" * 40, blob_of(root / "crates/g/two/src/lib.rt"),
                               {"mutants": 2, "killed": 0, "survived": 2, "timeout": 0})
            for rel, text in (records or {}).items():
                (root / "tests/mutants/two" / rel).parent.mkdir(parents=True, exist_ok=True)
                (root / "tests/mutants/two" / rel).write_text(text.replace("STAMP", stamp))
            dirs = {n: pathlib.PurePosixPath(f"crates/g/{n}") for n in ["one", "two"]}
            args = argparse.Namespace(changed="main", seed=5, count=4, budget=60, timeout=10, no_tests=True, test=[],
                                      rate_count=rate_count, rate_budget=rate_budget, no_log=False)
            out = io.StringIO()
            with mock.patch.multiple(mutants, ROOT=root, crate_dirs=lambda: dirs, crate_path=lambda n: str(dirs[n]),
                                     library_dirs=lambda: dirs, head_commit=lambda: "ab" * 20,
                                     label=lambda n: f"//{dirs[n]}:{n}", build=lambda *a: "survived",
                                     changed_paths=lambda base: ["crates/g/one/src/lib.rt", "crates/g/two/README.md"]), \
                    contextlib.redirect_stdout(out):
                code = mutants.sample_changed(args)
                if check:
                    check(root)
            self.assertEqual((root / "crates/g/one/src/lib.rt").read_text(), self.CRATE)
            self.assertEqual((root / "crates/g/two/src/lib.rt").read_text(), self.CRATE)
            return code, out.getvalue()

    def test_an_unlisted_survivor_fails_and_says_how_to_record_it(self):
        code, out = self.run_sample("plus-to-minus | let y = x - 1; | the same here\n")
        self.assertEqual(code, 1)
        self.assertIn("equivalent crates/g/one/src/lib.rt:3: plus-to-minus", out)
        self.assertIn("would be listed in tests/mutants/one.txt as: literal-plus-one | let y = x + 2; | WHY", out)

    def test_listed_survivors_pass(self):
        code, out = self.run_sample("plus-to-minus | let y = x - 1; | same\nliteral-plus-one | let y = x + 2; | same\n")
        self.assertEqual(code, 0, out)
        self.assertIn("2 crate(s) changed since main, 2 sampled", out)
        self.assertIn("kill rate: one: 0 of 2 killed (0%)\n", out)

    def test_a_crate_with_no_record_gives_a_kill_rate_and_never_fails(self):
        code, out = self.run_sample(None)
        self.assertEqual(code, 0, out)
        self.assertIn("two: 2 mutant(s) of the whole crate, for a kill rate", out)
        self.assertIn("kill rate: two: 0 of 2 killed (0%), from the whole crate (no record yet)", out)
        self.assertIn("two: survived in a file with no current record, so counted in the rate and not failed", out)

    def test_a_current_records_survivor_fails_and_a_stale_ones_does_not(self):
        code, out = self.run_sample(None, {"lib.txt": "STAMP\nplus-to-minus | let y = x - 1; | same\n"})
        self.assertEqual(code, 1, out)
        self.assertIn("equivalent crates/g/two/src/lib.rt:3: plus-to-minus", out)
        self.assertIn("would be listed in tests/mutants/two/lib.txt as: literal-plus-one | let y = x + 2; | WHY", out)
        self.assertIn("from the whole crate (per-file records)", out)
        # A stamp of other text is stale: the file has changed since its run, so it doesn't fail.
        stale = "# ran at " + "c" * 40 + " (file " + "d" * 40 + "): 2 mutants, 0 killed, 2 survived, 0 timed out"
        code, out = self.run_sample(None, {"lib.txt": stale + "\n"})
        self.assertEqual(code, 0, out)

    def test_the_rate_has_its_own_budget_and_count(self):
        code, out = self.run_sample(None, rate_budget=-1)
        self.assertIn("two: skipped, since the budget is spent", out)
        code, out = self.run_sample(None, rate_count=0)
        self.assertIn("two: skipped, since it has no record for every file and --rate-count is 0", out)

    def test_each_sample_is_logged(self):
        def check(root):
            rows = mutants.rates_summary(root / mutants.RATES)
            self.assertEqual([r[:4] for r in rows], [("one", 1, 2, 0), ("two", 1, 2, 0)])
        self.run_sample("plus-to-minus | let y = x - 1; | same\n", check=check)


if __name__ == "__main__":
    unittest.main()
