"""Tests of tools/python/split_default.py."""
import unittest

import split_default

ONE_LINE = "x = elim w.in_default-r.is [ | inl d ↦ a d | inr (inl d) ↦ b d | inr (inr d) ↦ c d ] y"
LINES = """  elim u.in_default.is [
    | inl d ↦ grind (d)
    | inr d ↦ grind (d, w)
  ]
"""


class SplitDefaultTest(unittest.TestCase):
    def test_splits_the_last_alternative_on_one_line(self):
        out, n = split_default.split(ONE_LINE)
        self.assertEqual(n, 1)
        self.assertIn("| inr (inr (inl d)) ↦ c d | inr (inr (inr d)) ↦ c d ]", out)
        self.assertIn("| inr (inl d) ↦ b d", out)

    def test_keeps_the_layout_of_one_per_line(self):
        out, _ = split_default.split(LINES)
        self.assertEqual(out, """  elim u.in_default.is [
    | inl d ↦ grind (d)
    | inr (inl d) ↦ grind (d, w)
    | inr (inr d) ↦ grind (d, w)
  ]
""")

    def test_times_adds_as_many(self):
        out, n = split_default.split(LINES, times=2)
        self.assertEqual(n, 2)
        self.assertIn("| inr (inr (inl d)) ↦ grind (d, w)", out)
        self.assertIn("| inr (inr (inr d)) ↦ grind (d, w)", out)

    def test_name_limits_the_lists(self):
        out, n = split_default.split(ONE_LINE + "\n" + LINES, name="in_default-r")
        self.assertEqual(n, 1)
        self.assertIn("| inr d ↦ grind (d, w)", out)

    def test_another_shape_is_an_error(self):
        with self.assertRaises(ValueError):
            split_default.split("elim w.in_default.is [ | inl d ↦ a | inr (inl d) ↦ b ]")


if __name__ == "__main__":
    unittest.main()
