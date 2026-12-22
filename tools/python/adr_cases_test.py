"""Tests of tools/python/adr_cases.py."""
import unittest

import adr_cases


class AdrCasesTest(unittest.TestCase):
    def test_citations(self):
        self.assertTrue(adr_cases.cited("ADR 0001 case 0004", "0004", "x.md"))
        self.assertTrue(adr_cases.cited("cases 0002 and 0003", "0003", "x.md"))
        self.assertTrue(adr_cases.cited("cases 0004, 0005 and 0006", "0005", "x.md"))
        self.assertTrue(adr_cases.cited("see [it](../adr/x.md)", "0007", "x.md"))
        self.assertFalse(adr_cases.cited("case 00041", "0004", "x.md"))
        self.assertFalse(adr_cases.cited("case 0005", "0004", "x.md"))

    def test_the_repository_agrees(self):
        self.assertEqual(adr_cases.check(), [])


if __name__ == "__main__":
    unittest.main()
