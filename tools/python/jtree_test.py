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


class SourceTest(unittest.TestCase):
    """The printer's choices that the round trip against Julia (jtree_check.py) found, one each."""

    @staticmethod
    def L(t, k="Identifier"):
        return Leaf(t, k)

    def src(self, t):
        from jtree import source
        return source(t)

    def test_precedence_and_chains(self):
        L, I = self.L, (lambda t: Leaf(t, "Integer"))
        self.assertEqual(self.src(Node("call-i", (L("a"), L("+"), Node("call-i", (L("b"), L("*"), L("c")))))), "a + b * c")
        # A chain's own left operand would join it.
        self.assertEqual(self.src(Node("call-i", (Node("call-i", (L("a"), L("+"), L("b"))), L("+"), L("c")))), "(a + b) + c")
        self.assertEqual(self.src(Node("call-i", (L("a"), L("-"), Node("call-i", (L("b"), L("-"), L("c")))))), "a - (b - c)")
        # Bit shifts bind tighter than `*`.
        self.assertEqual(self.src(Node("call-i", (Node("call-i", (I("8"), L("%"), I("4"))), L(">>"), L("y")))), "(8 % 4) >> y")
        self.assertEqual(self.src(Node("call-i", (I("8"), L("%"), Node("call-i", (I("4"), L(">>"), L("y")))))), "8 % 4 >> y")

    def test_unary_and_juxtaposition_against_power(self):
        L, I = self.L, (lambda t: Leaf(t, "Integer"))
        self.assertEqual(self.src(Node("call-i", (I("-1"), L("^"), I("2")))), "(-1) ^ 2")
        self.assertEqual(self.src(Node("call-i", (Node("juxtapose", (I("4"), L("y"))), L("^"), I("2")))), "(4y) ^ 2")
        self.assertEqual(self.src(Node("call-pre", (L("-"), I("1")))), "-(1)")

    def test_ranges_in_a_conditional(self):
        L = self.L
        rng = Node("call-i", (L("x"), L(":"), L("y")))
        self.assertEqual(self.src(Node("?", (L("a"), rng, L("b")))), "a ? (x : y) : b")

    def test_no_source_for_a_prefix_call_on_a_tuple(self):
        from jtree import PrintError
        with self.assertRaises(PrintError):
            self.src(Node("call-pre", (self.L("-"), Node("tuple-p", (self.L("a"), self.L("b"))))))


if __name__ == "__main__":
    unittest.main()
