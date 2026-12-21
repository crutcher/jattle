"""Tests of tools/lemmas.py over a small library made for the test.

    python3 -m unittest discover -s tools -p '*_test.py'
"""

import pathlib
import tempfile
import unittest

import lemmas


class LemmasTest(unittest.TestCase):
    def setUp(self):
        self.dir = tempfile.TemporaryDirectory()
        root = pathlib.Path(self.dir.name)
        self.saved = (lemmas.RATTLE, lemmas.ROOT, lemmas.JATTLE_CRATES)
        lemmas.RATTLE = root / "rattle"
        lemmas.ROOT = root / "jattle"
        (lemmas.RATTLE / "antt/lib/native/src").mkdir(parents=True)
        (lemmas.RATTLE / "antt/lib/native/src/List.antt").write_text(
            "pub take-suc : (l : List A) (j : ℕ) → j < length l\n"
            "    → take (suc j) l ≡ take j l ++ [ get_or l j d ]\n"
            "take-suc l j = refl\n"
            "pub ruleset lengths = (length-append, length-take)\n")
        (lemmas.ROOT / "crates/nat/proofs").mkdir(parents=True)
        (lemmas.ROOT / "crates/nat/proofs/Limbs.antt").write_text(
            "pub take-snoc : (xs : List ℕ) (i : ℕ) → take (i + 1) xs ≡ take i xs ++ [ get_or xs i 0 ]\n")
        lemmas.JATTLE_CRATES = {"nat"}

    def tearDown(self):
        lemmas.RATTLE, lemmas.ROOT, lemmas.JATTLE_CRATES = self.saved
        self.dir.cleanup()

    def found(self):
        return {(d[1], d[3]): d for d in lemmas.declarations()}

    def test_statements_run_over_lines_and_modules_are_named(self):
        found = self.found()
        statement = found[("take-suc", "native.List")][2]
        self.assertIn("take (suc j) l ≡ take j l ++ [ get_or l j d ]", statement)
        self.assertNotIn("refl", statement)
        self.assertIn(("take-snoc", "Rattle.nat.crate.proofs.Limbs"), found)

    def test_rule_sets_are_listed(self):
        found = self.found()
        self.assertEqual(found[("lengths", "native.List")][0], "ruleset")

    def test_the_shared_lemma_ranks_above_a_crate_copy(self):
        hits = []
        for kind, name, statement, module, note, where in lemmas.declarations():
            s = lemmas.score(["take", "++", "get_or"], name, statement, False)
            if s is not None and kind == "lemma":
                hits.append((s + lemmas.reach(module, note), name))
        hits.sort(reverse=True)
        self.assertEqual([n for _, n in hits], ["take-suc", "take-snoc"])

    def test_a_repeated_word_asks_for_repeats(self):
        # #515: `drop drop` found `drop`'s 208 statements, not `drop-drop` among the first.
        twice = "(m n : ℕ) (l : List A) → drop m (drop n l) ≡ drop (n + m) l"
        once = "(i : ℕ) (l : List A) → length (drop i l) ≡ length l - i"
        self.assertIsNotNone(lemmas.score(["drop", "drop"], "drop-drop", twice, False))
        self.assertIsNone(lemmas.score(["drop", "drop"], "length-drop", once, False))
        self.assertIsNotNone(lemmas.score(["drop"], "length-drop", once, False))

    def test_a_word_must_be_mentioned(self):
        self.assertIsNone(lemmas.score(["reverse"], "take-suc", "take (suc j) l ≡ take j l", False))


if __name__ == "__main__":
    unittest.main()
