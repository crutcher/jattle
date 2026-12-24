"""Tests of tools/python/proof_ledger.py on a repository made for them."""
import pathlib
import tempfile
import unittest

import proof_ledger as pl

LEDGER_HEAD = "| Id | Claim | Status | Rests on |\n|---|---|---|---|\n"


class LedgerTest(unittest.TestCase):
    def setUp(self):
        self.dir = tempfile.TemporaryDirectory()
        self.root = pathlib.Path(self.dir.name)
        self.old_root = pl.ROOT
        pl.ROOT = self.root
        self.old_crates = pl.CRATES
        pl.CRATES = {"a": "crates/a"}
        (self.root / "crates/a/src").mkdir(parents=True)
        (self.root / "crates/a/specs").mkdir(parents=True)
        (self.root / "tools/python").mkdir(parents=True)
        (self.root / "tests").mkdir()
        (self.root / "docs").mkdir()
        (self.root / "crates/a/src/lib.rt").write_text(
            "pub fn f(x: u32) -> u32\n    ensures { result ≡ specs.f x }\n{\n    x\n}\n"
            "fn g(x: u32) -> u32 { x }\n#[test]\nfn checks_f() {}\n")
        (self.root / "crates/a/specs/Lib.antt").write_text("pub f-thm : ⊤\nabbrev pub other : ⊤\n")
        (self.root / "tools/python/difftest.py").write_text('CRATES = {\n    "a": {\n        "ops": {\n            "add": ["int"],\n        },\n    },\n}\n')

    def tearDown(self):
        pl.ROOT = self.old_root
        pl.CRATES = self.old_crates
        self.dir.cleanup()

    def ledger(self, rows, where="crates/a/PROOFS.md"):
        path = self.root / where
        path.write_text("# a\n\n" + LEDGER_HEAD + "\n".join(rows) + "\n")
        return path

    def load(self):
        return pl.load()

    def test_a_reject_fixture_proves_nothing(self):
        for side in ("accept", "reject"):
            (self.root / "crates/a/laws" / side).mkdir(parents=True)
            (self.root / "crates/a/laws" / side / "A.antt").write_text(f"pub {side}-thm : ⊤\n")
        self.assertTrue(pl.theorem_exists("a", "accept-thm"))
        self.assertFalse(pl.theorem_exists("a", "reject-thm"))

    def test_missing_lists_uncited_contracts(self):
        (self.root / "crates/a/src/more.rt").write_text(
            "pub fn h(x: u32) -> u32\n    ensures { result ≡ x }\n{\n    x\n}\n"
            "fn private(x: u32) -> u32\n    ensures { result ≡ x }\n{\n    x\n}\n")
        (self.root / "crates/a/src/tests").mkdir()
        (self.root / "crates/a/src/tests/t.rt").write_text("pub fn in_test(x: u32) -> u32\n    ensures { result ≡ x }\n{\n    x\n}\n")
        self.ledger(["| `a.f` | f is its spec | proved: `f` | |"])
        found = [(c, n) for c, n, _ in pl.missing()]
        self.assertEqual(found, [("a", "h")])

    def test_a_good_ledger(self):
        self.ledger([
            "| `a.f` | f is its spec | proved: `f` | |",
            "| `a.thm` | a theorem | proved: `f-thm` | `a.f` |",
            "| `a.julia` | the spec is Julia's | checked: `checks_f` on 3 cases | |",
            "| `a.diff` | add is Julia's | checked: `difftest a add` | |",
            "| `a.script` | a script checks it | checked: `tools/python/difftest.py` | |",
            "| `a.later` | later | open: #12 | |",
        ])
        claims, errors = self.load()
        self.assertEqual(errors, [])
        levels = pl.transitive(claims)
        self.assertEqual(levels["a.thm"], "proved")
        self.assertEqual(levels["a.later"], "open")

    def test_a_traits_method_declared_with_its_contract(self):
        (self.root / "crates/a/src/tr.rt").write_text(
            "pub trait T {\n    fn m(self) -> u8\n        requires { ⊤ }\n        ensures { result ≡ 1 };\n\n    fn plain(self) -> u8;\n}\n")
        self.ledger(["| `a.m` | m is 1 | proved: `T::m` | |"])
        claims, errors = self.load()
        self.assertEqual(errors, [])
        self.ledger(["| `a.plain` | no contract | proved: `T::plain` | |"])
        claims, errors = self.load()
        self.assertEqual(len(errors), 1)

    def test_marks_are_the_roots(self):
        self.ledger(["| `a.marks` | every function ends and never panics | proved: `marks` | |"])
        claims, errors = self.load()
        self.assertEqual(len(errors), 1)
        (self.root / "crates/a/src/lib.rt").write_text("#![total]\n#![never_panics]\n" + (self.root / "crates/a/src/lib.rt").read_text())
        claims, errors = self.load()
        self.assertEqual(errors, [])

    def test_a_script_needs_an_sh_test_that_runs_it(self):
        self.ledger(["| `a.host` | the host works | checked: `crates/a/tests/host_test.sh` | |"])
        (self.root / "crates/a/tests").mkdir()
        build = self.root / "crates/a/tests/BUILD.bazel"
        rule = 'sh_test(\n    name = "host_test",\n    srcs = ["host_test.sh"],\n)\n'
        build.write_text(rule)
        self.assertEqual(len(self.load()[1]), 1)  # no script
        (self.root / "crates/a/tests/host_test.sh").write_text("")
        self.assertEqual(self.load()[1], [])
        build.write_text(rule.replace("host_test.sh", "other.sh") + 'filegroup(\n    srcs = ["host_test.sh"],\n)\n')
        self.assertEqual(len(self.load()[1]), 1)  # nothing runs it
        build.unlink()
        self.assertEqual(len(self.load()[1]), 1)

    def test_names_that_dont_exist(self):
        self.ledger([
            "| `a.g` | g has no ensures | proved: `g` | |",
            "| `a.nope` | no such theorem | proved: `missing-thm` | |",
            "| `a.t` | no such test | checked: `no_test` | |",
            "| `a.d` | no such op | checked: `difftest a sub` | |",
        ])
        _, errors = self.load()
        self.assertEqual(len(errors), 4, errors)

    def test_ids_and_rests(self):
        self.ledger([
            "| `a.f` | one | proved: `f` | `a.missing` |",
            "| `a.f` | twice | proved: `f` | |",
            "| `b.f` | another crate's id | proved: `f` | |",
            "| a.f | not ticked | proved: `f` | |",
        ])
        _, errors = self.load()
        text = "\n".join(errors)
        self.assertIn("rests on `a.missing`", text)
        self.assertIn("is also at", text)
        self.assertIn("isn't the crate's", text)
        self.assertIn("one backticked", text)

    def test_transitive_status_is_the_weakest(self):
        self.ledger([
            "| `a.f` | f | proved: `f` | `a.assumed` |",
            "| `a.assumed` | under an assumption | proved: `f-thm`, assuming: small inputs | `a.checked` |",
            "| `a.checked` | checked only | checked: `checks_f` | |",
        ])
        self.ledger(["| `stack.top` | the stack | composed | `a.f` |"], "docs/PROOFS.md")
        claims, errors = self.load()
        self.assertEqual(errors, [])
        levels = pl.transitive(claims)
        self.assertEqual(levels["a.assumed"], "checked")
        self.assertEqual(levels["stack.top"], "checked")
        self.assertIn("stack.top: checked", pl.summary(claims, levels))

    def test_a_bad_status_and_composed_outside_the_stack(self):
        self.ledger([
            "| `a.x` | x | believed | |",
            "| `a.y` | y | composed | `a.x` |",
        ])
        _, errors = self.load()
        text = "\n".join(errors)
        self.assertIn("a status is", text)
        self.assertIn("`composed` is for docs/PROOFS.md", text)

    def test_signatures_with_clauses(self):
        (self.root / "crates/a/src/more.rt").write_text(
            "pub fn h(x: u32) -> u32\n    requires { x < 2 ^ 8 }\n    ensures {\n        result ≡ x\n    }\n{\n    x\n}\n"
            "fn bare(x: u32) -> u32 { x }\n"
            "fn next(x: u32) -> u32\n    ensures { result ≡ x }\n{\n    x\n}\n"
            "impl A {\n    pub fn method(&self) -> u32\n        ensures { result ≡ 1 }\n    {\n        1\n    }\n}\n")
        self.ledger([
            "| `a.h` | a requires before the ensures | proved: `h` | |",
            "| `a.bare` | no clauses, before one that has them | proved: `bare` | |",
            "| `a.method` | an indented method | proved: `method` | |",
        ])
        _, errors = self.load()
        self.assertEqual(len(errors), 1, errors)
        self.assertIn("`bare`", errors[0])

    def test_a_cycle_is_open(self):
        self.ledger([
            "| `a.p` | p | proved: `f` | `a.q` |",
            "| `a.q` | q | proved: `f-thm` | `a.p` |",
        ])
        claims, errors = self.load()
        self.assertEqual(errors, [])
        self.assertEqual(pl.transitive(claims)["a.p"], "open")


if __name__ == "__main__":
    unittest.main()
