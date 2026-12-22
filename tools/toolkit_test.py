"""Tests of tools/toolkit.py."""
import pathlib
import tempfile
import unittest

import toolkit


class ToolkitTest(unittest.TestCase):
    def test_root_holds_the_tools(self):
        self.assertTrue((toolkit.ROOT / "tools" / "toolkit.py").is_file())

    def test_reference_julia_is_a_version(self):
        self.assertRegex(toolkit.reference_julia(), r"^\d+\.\d+\.\d+")

    def test_rattle_enum(self):
        with tempfile.TemporaryDirectory() as d:
            p = pathlib.Path(d) / "x.rt"
            p.write_text("/// doc\npub enum Kind {\n    /// a\n    Alpha,\n    Beta(u32),\n    Gamma,\n}\n\npub enum Other {\n    X,\n}\n")
            self.assertEqual(toolkit.rattle_enum(p, "Kind"), [("Alpha", ""), ("Beta", "(u32)"), ("Gamma", "")])
            self.assertEqual(toolkit.rattle_variants(p, "Other"), ["X"])
            with self.assertRaises(ValueError):
                toolkit.rattle_enum(p, "Missing")

    def test_no_julia_is_none(self):
        self.assertIsNone(toolkit.julia_version("/nonexistent/julia"))
        self.assertFalse(toolkit.have_reference_julia("/nonexistent/julia"))


if __name__ == "__main__":
    unittest.main()
