"""Tests of tools/python/split_default_arms.py.

    python3 -m unittest discover -s tools/python -p '*_test.py'
"""

import unittest

import split_default_arms as s


class SplitTest(unittest.TestCase):
    def test_one_line_list(self):
        text = "x = elim w.in_default-v.is [ | inl a ↦ f a | inr (inl b) ↦ g b | inr (inr c) ↦ h c ] refl"
        new, n = s.split(text)
        self.assertEqual(n, 1)
        self.assertEqual(new, "x = elim w.in_default-v.is [ | inl a ↦ f a | inr (inl b) ↦ g b"
                              " | inr (inr (inl c)) ↦ h c | inr (inr (inr c)) ↦ h c ] refl")

    def test_layout_kept_across_lines(self):
        text = "elim k.in_default.is [\n    | inl a ↦ f a\n    | inr c ↦ (h c)\n  ]"
        new, n = s.split(text)
        self.assertEqual(n, 1)
        self.assertEqual(new, "elim k.in_default.is [\n    | inl a ↦ f a\n    | inr (inl c) ↦ (h c)\n    | inr (inr c) ↦ (h c)\n  ]")

    def test_nested_brackets_and_other_elims_untouched(self):
        text = "elim e.branch [ | inl a ↦ a | inr b ↦ b ] ; elim q.in_default-r.is [ | inl a ↦ [a] | inr c ↦ (c, [c]) ]"
        new, n = s.split(text)
        self.assertEqual(n, 1)
        self.assertTrue(new.startswith("elim e.branch [ | inl a ↦ a | inr b ↦ b ] ;"))
        self.assertTrue(new.endswith("| inr (inl c) ↦ (c, [c]) | inr (inr c) ↦ (c, [c]) ]"))

    def test_pattern_narrows(self):
        text = "elim a.in_default-x.is [ | inr c ↦ c ] elim b.in_default-r.is [ | inr c ↦ c ]"
        new, n = s.split(text, r"b\.in_default-r\.is")
        self.assertEqual(n, 1)
        self.assertIn("elim a.in_default-x.is [ | inr c ↦ c ]", new)

    def test_lines_narrow(self):
        text = "elim u.in_default.is [ | inr c ↦ c ]\nelim u.in_default.is [ | inr c ↦ c ]"
        new, n = s.split(text, lines={2})
        self.assertEqual(n, 1)
        self.assertEqual(new.split("\n")[0], "elim u.in_default.is [ | inr c ↦ c ]")

    def test_insert_shifts_the_later_alternatives(self):
        text = "elim k.match-r.branch [\n    | inl w ↦ a\n    | inr (inl w) ↦ b\n    | inr (inr w) ↦ c\n  ]"
        new, n = s.insert(text, {1}, 1)
        self.assertEqual(n, 1)
        self.assertEqual(new, "elim k.match-r.branch [\n    | inl w ↦ a\n    | inr (inl w) ↦ grind\n"
                              "    | inr (inr (inl w)) ↦ b\n    | inr (inr (inr w)) ↦ c\n  ]")

    def test_an_unexpected_last_alternative_is_refused(self):
        with self.assertRaises(ValueError):
            s.split("elim a.in_default.is [ | inl a ↦ a ]")


if __name__ == "__main__":
    unittest.main()
