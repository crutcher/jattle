"""Tests of tools/python/devout.py, on `.dev` output as Rattle prints it."""
import unittest

from devout import ANSI, fields, parse

SAMPLE = """\x1b[31merror\x1b[0m: `scan-word` has goals that its tactic doesn't prove
  --> crates/lexer/src/scan.rt:12:1
      requires : ⟦start < length text⟧
      loop-i : { invariant : ⟦i ≤ n⟧; measure : ℕ; }
    goal returns, line 20 : ⟦(result ≡ word text start)⟧
      -- no longer known: loop-i
      push : { ensures : ⟦value : x; length : y⟧; }
    goal returns-2, line 24 : ⟦result ≡ none⟧
    otherwise answer each goal in proofs/, like this:
error: expected `)`
  --> crates/lexer/src/scan.rt:30:4
"""


class DevoutTest(unittest.TestCase):
    def test_goals_and_their_facts(self):
        items = list(parse(ANSI.sub("", SAMPLE)))
        self.assertEqual([i[0] for i in items], ["goals", "error"])
        _, fn, loc, goals = items[0]
        self.assertEqual((fn, loc), ("scan-word", "crates/lexer/src/scan.rt:12:1"))
        self.assertEqual([(g[0], g[1], g[2]) for g in goals],
                         [("returns", "20", "⟦(result ≡ word text start)⟧"), ("returns-2", "24", "⟦result ≡ none⟧")])
        self.assertEqual(goals[0][3], {"requires": ["requires"], "loop-i": ["loop-i.invariant", "loop-i.measure"]})
        # A fact that is no longer known is dropped; one learned later is added.
        self.assertEqual(goals[1][3], {"requires": ["requires"], "push": ["push.ensures.value", "push.ensures.length"]})
        self.assertTrue(items[1][1].startswith("error: expected `)`"))

    def test_fields(self):
        self.assertEqual(fields("{ a : T; b : { c : U; }; }", "k."), ["k.a", "k.b.c"])
        self.assertEqual(fields("ℕ", "k."), ["k"])


if __name__ == "__main__":
    unittest.main()
