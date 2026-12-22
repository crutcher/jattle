"""Tests of jtree.py (#747): every conformance `.tree` file reads and writes back byte for byte, and
the leaf kinds, the one-line form and the errors."""
import pathlib
import unittest

from jtree import Leaf, Node, TreeError, one_line, read, tree_lines, write
from toolkit import ROOT


class CorpusTest(unittest.TestCase):
    def test_every_tree_file_round_trips(self):
        files = sorted((ROOT / "tests" / "conformance" / "parse").rglob("*.tree"))
        self.assertGreater(len(files), 300)
        for f in files:
            text = f.read_text()
            n = tree_lines(text)
            tree_text = "\n".join(text.split("\n")[:n]) + "\n"
            with self.subTest(file=str(f.relative_to(ROOT))):
                self.assertEqual(write(read(text, kinds=False)), tree_text)


class FormTest(unittest.TestCase):
    T = Node("call-i", (Leaf("x", "Identifier"), Leaf("+", "Identifier"), Leaf("1", "Integer")))

    def test_write_and_read_with_kinds(self):
        text = "(call-i\n  x::Identifier\n  +::Identifier\n  1::Integer)\n"
        self.assertEqual(write(self.T), text)
        self.assertEqual(read(text), self.T)
        self.assertEqual(read(text, kinds=True), self.T)

    def test_one_line_is_julias(self):
        self.assertEqual(one_line(self.T), "(call-i x::Identifier +::Identifier 1::Integer)")

    def test_leaves_with_spaces_and_parentheses(self):
        t = Node("toplevel", (Node("var", (Leaf("a b)", "Identifier"),)), Node("string", (Leaf('"x)"', "String"),))))
        self.assertEqual(read(write(t)), t)
        # Without kinds the closers are still counted from the structure.
        bare = Node("toplevel", (Node("var", (Leaf("a b)"),)),))
        self.assertEqual(read(write(bare), kinds=False), bare)

    def test_empty_node_and_operator_leaf(self):
        t = Node("toplevel", (Node("tuple"), Leaf("::", "Identifier"), Node("block", (Node("block"),))))
        self.assertEqual(read(write(t)), t)

    def test_diagnostics_after_the_tree_are_left(self):
        text = "(toplevel\n  (error))\nerror\t1\t0\tunexpected\n"
        self.assertEqual(read(text, kinds=False), Node("toplevel", (Node("error"),)))
        self.assertEqual(tree_lines(text), 2)

    def test_errors(self):
        with self.assertRaises(TreeError):
            read("x\n")
        with self.assertRaises(TreeError):
            read("(a\n  b\n")          # not closed
        with self.assertRaises(TreeError):
            read("(a\n      b))\n")    # skips a level
        with self.assertRaises(TreeError):
            read("(a\n  b\n  c)\n", kinds=True)  # a leaf without its kind


if __name__ == "__main__":
    unittest.main()
