"""Tests of tools/python/difftest_split.py (#1768), on a small single file of two crates."""
import pathlib
import subprocess
import sys
import tempfile
import unittest

import difftest_split
from difftest_split import Layout, check, port, split, write

OLD = '''"""The old file."""
import random

from jtree import source

W = 1 << 64


def more(c):
    return c.draw(1) == 1


def gen_word(c):
    return c.draw(W - 1)


LIMBS = 4


def gen_nat(c):
    """A natural."""
    n = 0
    while more(c) and n < LIMBS:
        n = n * W + gen_word(c)
    return n


def gen_text(c):
    return source(random.choice("ab"))


def unused():
    return 0


GENERATORS = {"word": gen_word, "nat": gen_nat,
              "text": gen_text}

CRATES = {
    "nat": {
        "driver": "//nat",
        "ops": {
            "add": ["nat", "nat"],
            "shl": ["nat", "word"],
        },
    },
    "syntax": {
        "driver": "//syntax",
        "ops": {
            "lex": ["text"],
            "at": ["text", "word"],
        },
    },
}


def main():
    return sorted(CRATES)


if __name__ == "__main__":
    main()
'''


class SplitTest(unittest.TestCase):
    def setUp(self):
        folder = tempfile.TemporaryDirectory()
        self.addCleanup(folder.cleanup)
        self.root = pathlib.Path(folder.name)
        write(self.root, split(OLD))

    def read(self, name):
        return (self.root / name).read_text()

    def port(self, head):
        layout = Layout(self.root)
        log, conflicts = port(layout, OLD, head)
        layout.write()
        return log, conflicts

    def test_each_item_goes_where_its_crates_reach_it(self):
        nat, syntax, common, engine = (self.read(f) for f in ("difftest_gens/nat.py", "difftest_gens/syntax.py", "difftest_gens/common.py", "difftest.py"))
        # One crate reaches gen_nat, its helper and its constant; two reach gen_word and W; none reach `unused`.
        for name in ("def gen_nat", "def more", "LIMBS = 4"):
            self.assertIn(name, nat)
        self.assertIn("def gen_text", syntax)
        self.assertIn("from jtree import source\n", syntax)
        self.assertIn("import random\n", syntax)
        for name in ("def gen_word", "W = 1 << 64"):
            self.assertIn(name, common)
        for name in ("def unused", "def main", 'if __name__ == "__main__":', "from difftest_gens import *"):
            self.assertIn(name, engine)
        self.assertNotIn("def gen_", engine)

    def test_the_tables_have_one_entry_a_line(self):
        self.assertIn('GENERATORS = {\n    "nat": gen_nat,\n}\n', self.read("difftest_gens/nat.py"))
        self.assertIn('GENERATORS = {\n    "word": gen_word,\n}\n', self.read("difftest_gens/common.py"))
        self.assertIn('CRATE = {\n    "driver": "//nat",\n    "ops": {\n        "add": ["nat", "nat"],\n', self.read("difftest_gens/nat.py"))
        self.assertEqual(check(Layout(self.root)), [])

    def test_the_modules_give_the_old_files_tables(self):
        code = "import difftest; print(sorted(difftest.GENERATORS), list(difftest.CRATES), difftest.CRATES['nat']['ops']['shl'], difftest.gen_nat.__module__, difftest.main())"
        (self.root / "jtree.py").write_text("def source(x):\n    return x\n")
        run = subprocess.run([sys.executable, "-c", code], cwd=self.root, capture_output=True, text=True)
        self.assertEqual(run.stdout, "['nat', 'text', 'word'] ['nat', 'syntax'] ['nat', 'word'] difftest_gens.nat ['nat', 'syntax']\n", run.stderr)

    def test_a_new_generator_and_operation_go_to_their_crate(self):
        head = OLD.replace("def gen_text(c):", 'def gen_shift(c):\n    return c.draw(63)\n\n\ndef gen_text(c):')
        head = head.replace('"nat": gen_nat,', '"nat": gen_nat, "shift": gen_shift,').replace('            "shl": ["nat", "word"],\n', '            "shl": ["nat", "shift"],\n            "shr": ["nat", "shift"],\n')
        log, conflicts = self.port(head)
        self.assertEqual(conflicts, [])
        self.assertEqual(log, ["added `gen_shift` to nat", "GENERATORS['shift']: set in nat", "changed nat's CRATE"])
        nat = self.read("difftest_gens/nat.py")
        self.assertIn("    return n\n\n\ndef gen_shift(c):\n    return c.draw(63)\n", nat)
        self.assertIn('GENERATORS = {\n    "nat": gen_nat,\n    "shift": gen_shift,\n}\n', nat)
        self.assertIn('        "shl": ["nat", "shift"],\n        "shr": ["nat", "shift"],\n', nat)
        self.assertEqual(check(Layout(self.root)), [])
        # Made twice, it changes nothing more.
        self.assertEqual(self.port(head), ([], []))

    def test_a_change_for_a_crate_in_typescript_is_left_for_a_hand_port(self):
        # nat's generators moved to TypeScript (#1971): its Python module is gone. B42's #2131 added a
        # generator and an operation for such a crate, and the port put the generator in common.py.
        top = self.root / "repo"
        py = top / "tools" / "python"
        py.mkdir(parents=True)
        write(py, split(OLD))
        (py / "difftest_gens" / "nat.py").unlink()
        ts = top / "tools" / "typescript" / "lib" / "difftest_gens"
        ts.mkdir(parents=True)
        (ts / "nat.ts").write_text("export const CRATE = {};\n")
        common = (py / "difftest_gens" / "common.py").read_text()
        head = OLD.replace("def gen_text(c):", 'def gen_shift(c):\n    return c.draw(63)\n\n\ndef gen_text(c):')
        head = head.replace('"nat": gen_nat,', '"nat": gen_nat, "shift": gen_shift,').replace('            "shl": ["nat", "word"],\n', '            "shl": ["nat", "shift"],\n')
        layout = Layout(py)
        log, conflicts = port(layout, OLD, head)
        layout.write()
        where = "tools/typescript/lib/difftest_gens/nat.ts"
        self.assertEqual(conflicts, [
            f"`gen_shift` is new, for `nat`, whose generators are TypeScript's now: port it by hand to {where} (and regenerate its seed-1 cases)",
            f"GENERATORS['shift'] is changed, for `nat`, whose generators are TypeScript's now: port it by hand to {where} (and regenerate its seed-1 cases)",
            f"its CRATE is changed, for `nat`, whose generators are TypeScript's now: port it by hand to {where} (and regenerate its seed-1 cases)",
        ])
        self.assertEqual((py / "difftest_gens" / "common.py").read_text(), common)

    def test_a_change_merges_where_the_function_lives_now(self):
        # Since the split, the module's own copy gained a line; the old file's change is to another line.
        path = self.root / "difftest_gens/nat.py"
        path.write_text(path.read_text().replace('    """A natural."""\n', '    """A natural, of limbs."""\n'))
        log, conflicts = self.port(OLD.replace("        n = n * W + gen_word(c)\n", "        n = (n << 64) + gen_word(c)\n"))
        self.assertEqual((log, conflicts), (["changed `gen_nat` in nat"], []))
        self.assertIn('    """A natural, of limbs."""\n    n = 0\n    while more(c) and n < LIMBS:\n        n = (n << 64) + gen_word(c)\n', path.read_text())

    def test_both_sides_changing_one_line_is_left_with_markers(self):
        path = self.root / "difftest_gens/nat.py"
        path.write_text(path.read_text().replace("n * W + gen_word(c)", "n * W | gen_word(c)"))
        log, conflicts = self.port(OLD.replace("n * W + gen_word(c)", "(n << 64) + gen_word(c)"))
        self.assertEqual(len(conflicts), 1)
        self.assertIn("`gen_nat` in nat: both sides changed it", conflicts[0])
        self.assertIn("<<<<<<<", path.read_text())

    def test_a_helper_a_second_crate_starts_to_use_moves_to_common(self):
        head = OLD.replace('def gen_text(c):\n    return source(random.choice("ab"))', 'def gen_text(c):\n    return source(random.choice("ab")) if more(c) else ""')
        log, conflicts = self.port(head)
        self.assertEqual(conflicts, [])
        self.assertEqual(log, ["changed `gen_text` in syntax", "moved `more` from nat to common: syntax uses it now"])
        self.assertIn("def more(c):", self.read("difftest_gens/common.py"))
        self.assertNotIn("def more(c):", self.read("difftest_gens/nat.py"))
        self.assertEqual(check(Layout(self.root)), [])

    def test_a_removed_function_and_generator_name_go(self):
        head = OLD.replace('def gen_text(c):\n    return source(random.choice("ab"))\n\n\n', "").replace(',\n              "text": gen_text}', "}")
        head = head.replace('"lex": ["text"],', '"lex": ["word"],').replace('"at": ["text", "word"],', '"at": ["word", "word"],')
        log, conflicts = self.port(head)
        self.assertEqual(conflicts, [])
        syntax = self.read("difftest_gens/syntax.py")
        self.assertNotIn("gen_text", syntax)
        self.assertIn("GENERATORS = {\n}\n", syntax)

    def test_check_names_a_crate_that_uses_anothers_name(self):
        path = self.root / "difftest_gens/syntax.py"
        path.write_text(path.read_text().replace('return source(random.choice("ab"))', "return more(c)"))
        self.assertEqual(check(Layout(self.root)), ["syntax.py: `gen_text` uses `more`, which is in nat: a name two crates use belongs in common.py"])
        path = self.root / "difftest_gens/nat.py"
        path.write_text(path.read_text().replace('    "nat": gen_nat,\n', '    "nat": gen_nat, "n2": gen_nat,\n'))
        self.assertIn("nat.py: GENERATORS has two entries on one line; write one a line", check(Layout(self.root)))


if __name__ == "__main__":
    unittest.main()
