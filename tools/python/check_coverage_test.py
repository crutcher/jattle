"""Tests of tools/python/check_coverage.py's AnTT writing (#2127).

    python3 -m unittest discover -s tools/python -p '*_test.py'
"""

import unittest

import check_coverage


class AnttTest(unittest.TestCase):
    def test_bytes_escapes_and_ends_in_a_newline(self):
        self.assertEqual(check_coverage.antt_bytes('x = 1\nprint("a\\\\")'), 'x = 1\\nprint(\\"a\\\\\\\\\\")\\n')

    def test_env(self):
        self.assertEqual(check_coverage.antt_env(""), "[]")
        self.assertEqual(check_coverage.antt_env("x=Int,y=Bool"), '(bytes "x", tint) ∷ (bytes "y", tbool) ∷ []')

    def test_agree_file_has_one_proof_a_statement(self):
        text = check_coverage.agree_file(["x = 1\n", "y\n"], [(1, 1, "", "Int"), (2, 1, "x=Int", "None")], 2)
        self.assertIn("pub a1-1 : chk_top 16 ([]) (nth p1 0) ≡ some tint", text)
        self.assertIn('pub a2-1 : chk_top 16 ((bytes "x", tint) ∷ []) (nth p2 0) ≡ some tnone', text)
        self.assertEqual(text.count("= refl"), 2)


if __name__ == "__main__":
    unittest.main()
