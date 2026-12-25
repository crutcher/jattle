"""Tests of jtree.py (#747): every conformance `.tree` file reads and writes back byte for byte, and
the leaf kinds, the one-line form and the errors; the printer's rules (#748); and templates (#749)."""
import re
import subprocess
import unittest

from jtree import Leaf, Node, PrintError, TemplateError, TreeError, atom, one_line, read, source, template, tree_lines, write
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
    """The printer's choices that the round trip against Julia (jtree_check.ts) found, one each."""

    @staticmethod
    def L(t, k="Identifier"):
        return Leaf(t, k)

    def src(self, t):
        return source(t)

    def prints(self, *cases):
        """Each template, with no holes, prints as the source beside it."""
        for text, want in cases:
            with self.subTest(tree=text):
                self.assertEqual(source(template(text).fill()), want)

    def refuses(self, *cases):
        for text in cases:
            with self.subTest(tree=text), self.assertRaises(PrintError):
                source(template(text).fill())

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

    def test_pairs_bind_below_every_other_operator(self):
        self.prints(("(call-i (call-i a => b) < c)", "(a => b) < c"), ("(call-i a => (|| b c))", "a => b || c"),
                    ("(call-i (call-i a => b) => c)", "(a => b) => c"), ("(|| z (call-i a => b))", "z || (a => b)"),
                    ("(? (call-i a => b) y z)", "(a => b) ? y : z"),
                    # A `?` before `=>` would take the pair into its last branch.
                    ("(call-i (? a b c) => d)", "(a ? b : c) => d"),
                    ("(if (call-i a => b) (block))", "if (a => b)\nend"),
                    ("(while (call-i a => b) (block))", "while (a => b)\nend"),
                    ("(call f (call-i a => b))", "f(a => b)"))

    def test_strings(self):
        self.prints(('(string x " a")', '"$x a"'), ('(string x "a")', '"$(x)a"'), ('(string x "!")', '"$(x)!"'),
                    ('(string x "é")', '"$(x)é"'), ('(string x y)', '"$x$y"'), ('(string (call-i a + b))', '"$(a + b)"'),
                    ('(string (string "a"))', '"$("a")"'), ('(string (= a 1))', '"$(a = 1)"'), ('(string 1)', '"$(1)"'),
                    # A string on the line before a statement would document it.
                    ('(toplevel (string "s") q)', '"s"\n\nq\n'), ('(toplevel (toplevel-; a (string x)) q)', 'a; "$x"\n\nq\n'),
                    ('(block (string "s") q)', 'begin\n    "s"\n\n    q\nend'))
        # Two texts would be one, an unescaped `$` would interpolate, and a text alone isn't a tree.
        self.refuses('(string "a" "b")', '(string x "")', '(string "$x")', '(call f "a")', "(string (tuple a b))")

    def test_subtype_forms(self):
        self.prints(("(<: a b)", "a <: b"), ("(>: a (<: b c))", "a >: (b <: c)"), ("(comparison a <: b <: c)", "a <: b <: c"),
                    ("(<:-pre a)", "<:a"), ("(call-i (>:-pre a) + b)", ">:a + b"), ("(<:-pre (call-i a ^ b))", "<:a ^ b"),
                    ("(curly A (<:-pre B))", "A{<:B}"))
        # `a <: b` reads as `(<: a b)`, `<:a` as `<:-pre` and `&a` as `&`.
        self.refuses("(call-i a <: b)", "(call-pre <: a)", "(call-pre & a)", "(call <: a b)")

    def test_what_would_join_its_neighbour_is_bracketed(self):
        self.prints(("(curly (call-i a + b) B)", "(a + b){B}"), ("(ref (if a (block)) 1)", "(if a\nend)[1]"),
                    ("(call-i (return a) + z)", "(return a) + z"), ("(&& c (return x))", "c && (return x)"),
                    ("(= x (return y))", "x = return y"), ("(vect (= a (return b)) c)", "[(a = return b), c]"),
                    ("(call-i (break) + z)", "(break) + z"), ("(call-i (... a) => b)", "(a...) => b"),
                    ("(call-i a => (... b))", "a => b..."), ("(juxtapose (call-i a + b) x)", "(a + b)x"),
                    ("(call-i + * b)", "(+) * b"), ("(call f +)", "f(+)"), ("(call-i a => (= b c))", "a => (b = c)"))

    def test_trees_with_no_source(self):
        # A bare tuple among a list's commas would be more of its items.
        self.refuses("(vect (tuple a b))", "(curly A (tuple a b))", "(ref a (tuple b c))", "(let (block (tuple a b)) (block))",
                     "(call-i (= (tuple a b) c) + d)",
                     # A child too many would be dropped, or read as something else.
                     "(= a b c)", "(|| a b c)", "(return a b)", "(if a (block) (block) (block))", "(tuple-p a)", "(tuple a)",
                     # `f() = a` reads as `function-=`, and `x = a` as `=`.
                     "(= (call f) a)", "(function-= x a)", "(function x (block))",
                     # `1(z)` and `(&a)b` aren't what they look like, and `for outer in in x` has no end of its name.
                     "(call 1 z)", "(juxtapose x y)", "(juxtapose (& a) b)", "(for (iteration (in (outer in) x)) (block))",
                     "(call-i a : b c d)", "(call-i a --> b)", "(op= a < b)", "(call-pre - (... a))")
        for leaf in (Leaf("end", "Identifier"), Leaf("a b", "Identifier"), Leaf("µ", "Identifier"), Leaf("1.50", "Float"),
                     Leaf("-0", "Integer"), Leaf("1.0e400", "Float"), Leaf("0x1", "HexInt"), Leaf("x")):
            with self.subTest(leaf=leaf), self.assertRaises(PrintError):
                source(leaf)

    def test_no_source_for_a_prefix_call_on_a_tuple(self):
        with self.assertRaises(PrintError):
            self.src(Node("call-pre", (self.L("-"), Node("tuple-p", (self.L("a"), self.L("b"))))))

    def test_for_over_several_iterations(self):
        self.prints(
            ("(for (iteration (in i (call-i 1 : 3)) (in j x)) (block))", "for i in 1 : 3, j in x\nend"),
            ("(for (iteration (in (outer i) x)) (block i))", "for outer i in x\n    i\nend"),
            ("(for (iteration (in (tuple-p a b) x)) (block))", "for (a, b) in x\nend"),
            # What is iterated binds tighter than a comparison: `for i in a < b` is an error.
            ("(for (iteration (in i (call-i a < b))) (block))", "for i in (a < b)\nend"))
        self.refuses("(for (iteration) (block))", "(for (iteration x) (block))")

    def test_an_assignment_as_a_condition(self):
        self.prints(("(if (= x a) (block) (elseif (= x b) (block)))", "if (x = a)\nelseif (x = b)\nend"),
                    ("(while (= x a) (block))", "while (x = a)\nend"))

    def test_iterations_are_written_three_ways(self):
        t = template("(for (iteration (in i x)) (block))").fill()
        self.assertEqual({source(t, lambda top: k if top == 2 else 0).split("\n")[0] for k in range(3)},
                         {"for i in x", "for i = x", "for i ∈ x"})

    def test_splats(self):
        self.prints(
            ("(call f a (... b))", "f(a, b...)"),
            ("(call f (... (call-i a + b)))", "f(a + b...)"),
            ("(call f (... (call-i a < b)))", "f((a < b)...)"),
            ("(function-= (call f (= (::-i a Int) 3) (... (::-i b Int))) a)", "f(a::Int = 3, b::Int...) = a"))

    def test_blocks(self):
        self.prints(("(block-p a (= b 1))", "(a; b = 1)"), ("(block-p a)", "(a;)"),
                    ("(call f (block (= x 1)))", "f(begin\n    x = 1\nend)"))
        # Lines or `;`: the tree doesn't show which.
        self.assertEqual(source(template("(block a b)").fill(), lambda top: top == 1), "begin\n    a; b\nend")
        # `begin` in an index is the first index, and `(;)` a tuple.
        self.refuses("(ref x (block a))", "(ref x (call f (block a)))", "(block-p)")

    def test_docstrings(self):
        """A docstring is on the line before what it documents, at the top level and in a block (#2076):
        JuliaSyntax's tree for `"Doc."` then `f(x) = 1` is the first."""
        self.prints(('(toplevel (doc (string "Doc.") (function-= (call f x) 1)) (call println (call f 1)))',
                     '"Doc."\nf(x) = 1\nprintln(f(1))\n'),
                    ('(block (doc (string "D") (= x 1)))', 'begin\n    "D"\n    x = 1\nend'))
        self.refuses('(doc (string "D"))')

    def test_docstrings_and_macro_calls_in_other_places(self):
        # Only a line of the top level or of a `begin` is documented.
        self.refuses('(if a (block (doc (string "D") x)))', '(call f (doc (string "D") x))')
        # A macro call takes all that follows it, and spaces part its arguments.
        self.prints(("(call-i (macrocall (macro_name m) a) + b)", "(@m a) + b"),
                    ("(vect (macrocall (macro_name m) a) b)", "[(@m a), b]"),
                    ("(macrocall (macro_name m) a +)", "@m a (+)"),
                    ("(macrocall (macro_name m) (macrocall (macro_name m)) b)", "@m (@m) b"),
                    ("(macrocall (macro_name m) (call-i a + b) (::-pre T))", "@m (a + b) (::T)"))
        # A bare tuple would take the next argument, only a call has a macro's name, and `outer ::T`
        # is a declaration of `outer`.
        self.refuses("(macrocall (macro_name m) (tuple a b) c)", "(macro_name m)", "(macrocall x a)",
                     "(for (iteration (in (outer (::-pre T)) x)) (block))")

    def test_macro_calls(self):
        """Macro calls as JuliaSyntax reads them (#2077): arguments after spaces, or in brackets right after
        the name, and a name qualified by a module."""
        self.prints(("(macrocall (macro_name inline) (function-= (call f x) 1))", "@inline f(x) = 1"),
                    ("(macrocall (. Base (macro_name propagate_inbounds)) (function-= (call f x) 1))",
                     "Base.@propagate_inbounds f(x) = 1"),
                    ("(function-= (call f (macrocall-p (macro_name nospecialize) x) y) 1)", "f(@nospecialize(x), y) = 1"),
                    ("(function (call f x) (block (macrocall (macro_name inline)) x))", "function f(x)\n    @inline\n    x\nend"),
                    ("(macrocall (macro_name noinline) (function (call f x) (block x)))", "@noinline function f(x)\n    x\nend"))

    def test_unnamed_parameters(self):
        """Unnamed parameters as JuliaSyntax reads them (#2078), alone and taking the rest."""
        self.prints(("(function-= (call f (::-pre Int) (... (::-pre Bool))) 1)", "f(::Int, ::Bool...) = 1"),
                    ("(function-= (call f x (::-pre (curly Union Int Bool))) x)", "f(x, ::Union{Int, Bool}) = x"))

    def test_operators_called_by_name(self):
        self.prints(("(call + a b)", "+(a, b)"), ("(call | a)", "|(a)"), ("(call - (... a))", "-(a...)"),
                    ("(call f (& x))", "f(&x)"),
                    # `-%` and `<|` are operators of their own.
                    ("(call-pre - (call % a))", "-(%(a))"))
        self.refuses("(call + a)", "(call & a b)")
        t = template("(comparison a < (call | b) == c)").fill()
        self.assertEqual(source(t, lambda top: top == 1), "a < |(b)==c")

    def test_what_follows_a_number(self):
        self.prints(("(juxtapose 2 x)", "2x"), ("(juxtapose 3 5)", "3(5)"), ("(juxtapose 2 (call f x))", "2f(x)"),
                    ("(juxtapose 0 x)", "0(x)"), ("(juxtapose 3 e)", "3(e)"), ("(juxtapose 3 f0)", "3(f0)"),
                    ("(juxtapose 3 true)", "3(true)"), ("(juxtapose 3 (call | a))", "3(|(a))"))


class TemplateTest(unittest.TestCase):
    def test_reads_as_the_tree_it_writes(self):
        t = template('(call-i x + (call f 1 -2 -0.0 5.0e-5 true "a (b" ::))').fill()
        leaves = [("1", "Integer"), ("-2", "Integer"), ("-0.0", "Float"), ("5.0e-5", "Float"), ("true", "Bool"),
                  ('"a (b"', "String"), ("::", "Identifier")]
        self.assertEqual(t.children[0], Leaf("x", "Identifier"))
        self.assertEqual(t.children[2], Node("call", (Leaf("f", "Identifier"),) + tuple(Leaf(*x) for x in leaves)))

    def test_random_trees_read_back(self):
        """JuliaSyntax's one-line form, kinds and all, is a template with no holes. The trees are
        jtree_check.ts's (`--emit`: its generator, seed 1)."""
        out = subprocess.run(["bun", str(ROOT / "tools" / "typescript" / "src" / "jtree_check.ts"), "--emit", "--count", "300",
                              "--seed", "1"], capture_output=True, text=True, check=True).stdout
        trees = out.splitlines()
        self.assertEqual(len(trees), 300)
        for line in trees:
            t = template(line).fill()
            self.assertEqual(one_line(t), line)
            # And with the kinds left out, which the spelling gives.
            bare = re.sub(r"::(Identifier|Integer|Float|Bool)(?=[ )])", "", line)
            self.assertEqual(template(bare).fill(), t)

    def test_holes_by_name(self):
        t = template("(call-i ?a ?op ?b)")
        self.assertEqual(one_line(t.fill(a="x", op="+", b=atom("1"))), "(call-i x::Identifier +::Identifier 1::Integer)")
        self.assertIs(template("(call-i ?a ?op ?b)"), t)  # read once
        self.assertEqual([h.name for h in t.holes], ["a", "op", "b"])
        self.assertEqual(template("?a:x").fill(a="y"), Leaf("y", "Identifier"))

    def test_the_heads_that_look_like_holes(self):
        t = template("(? ?c (... ?a) b)").fill(c="x", a="y")
        self.assertEqual((t.head, t.children[1].head), ("?", "..."))

    def test_sorts_are_made_from_left_to_right(self):
        seen = []

        def make(sort):
            seen.append(sort)
            return f"{sort.lower()}{len(seen)}"
        t = template("(? (call-i ?a:Int < ?b:Int) ?c:Bool ?d:Int)").fill(make, b="z")
        self.assertEqual(seen, ["Int", "Bool", "Int"])
        self.assertEqual(source(t), "int1 < z ? bool2 : int3")

    def test_a_name_twice_is_one_tree(self):
        made = iter("xyz")
        t = template("(= ?k:name (call-i ?k:name + ?a:name))").fill(lambda sort: next(made))
        self.assertEqual(source(t), "x = x + y")

    def test_holes_for_many(self):
        t = template("(call f ?args... (parameters ?kw...))")
        self.assertEqual(source(t.fill(args=["a", atom("1")], kw=[])), "f(a, 1; )")
        self.assertEqual(source(template("(block-p a ?rest:stmts...)").fill(lambda sort: ["b", "c"])), "(a; b; c)")

    def test_a_hole_left_or_filled_wrongly_is_refused(self):
        with self.assertRaisesRegex(TemplateError, "nothing fills `\\?b`"):
            template("(call-i ?a + ?b)").fill(a="x")
        with self.assertRaisesRegex(TemplateError, "nothing fills `\\?b`"):
            template("(call-i ?a + ?b)").fill(lambda sort: "x", a="x")  # no sort, so nothing to ask for
        with self.assertRaisesRegex(TemplateError, "no hole `\\?c`"):
            template("(call-i ?a + ?b)").fill(a="x", b="y", c="z")
        with self.assertRaisesRegex(TemplateError, "takes a tree"):
            template("(call f ?a)").fill(a=["x"])
        with self.assertRaisesRegex(TemplateError, "takes a tree"):
            template("(call f ?a)").fill(a=None)
        with self.assertRaisesRegex(TemplateError, "takes a list"):
            template("(call f ?a...)").fill(a="xy")

    def test_a_template_that_cannot_be_read(self):
        for text in ["", "(call f", "(call f))", "()", "((call f))", "a b", "(f ?A)", "(f ?a:b:c)", "?a...",
                     "(f ?a ?a:Int)", "(f ?a ?a...)", "(f 0x10)", "(f 1e3)", "(f a::Int)", "(f ::Identifier)", '(f "a)']:
            with self.subTest(text=text), self.assertRaises(TemplateError):
                template(text)


if __name__ == "__main__":
    unittest.main()
