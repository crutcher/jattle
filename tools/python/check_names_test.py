"""Tests of check_names.py."""
import unittest

import check_names


class ProblemsTest(unittest.TestCase):
    def test_a_qualified_name_passes(self):
        self.assertEqual(check_names.problems("a.md", "use `verify_that_pure!(x, eq(1))?`"), [])

    def test_prove_forms_pass(self):
        self.assertEqual(check_names.problems("a.md", "prove_that!(x, lt(9)); prove_true!(c);"), [])

    def test_each_bare_name_is_found(self):
        found = check_names.problems("a.md", "expect_that!(r, x, m)\nok\nassert_that!(x, m)")
        self.assertEqual(found, ["a.md:1: expect_that!", "a.md:3: assert_that!"])

    def test_a_line_about_googletest_is_exempt(self):
        self.assertEqual(check_names.problems("a.md", "googletest-rust's `verify_that!`"), [])

    def test_a_macro_definition_or_path_is_not_a_use(self):
        self.assertEqual(check_names.problems("a.rt", "$crate::expect_that!(x)"), [])


if __name__ == "__main__":
    unittest.main()
