"""Tests of ir_parity.py's reading and comparing, on answers written by hand: no driver or Julia."""

import unittest

import ir_parity as ip


def hexed(text):
    return text.encode().hex()


def code(names, *stmts):
    return (names, [ip.statement(s) for s in stmts])


class Reading(unittest.TestCase):
    def test_statements(self):
        self.assertEqual(ip.statement("Base.+(_1, Int64(0x1))"),
                         ("call", (("g", "Base", "+"), ("slot", 1), ("lit", "Int64(0x1)"))))
        self.assertEqual(ip.statement("_1 = %5"), ("assign", ("slot", 1), ("atom", ("ssa", 5))))
        self.assertEqual(ip.statement("Main.x = %3(%2)"),
                         ("assign", ("g", "Main", "x"), ("call", (("ssa", 3), ("ssa", 2)))))
        self.assertEqual(ip.statement("goto #7 if not %3"), ("gotoifnot", ("ssa", 3), ("label", 7)))
        self.assertEqual(ip.statement("goto #2"), ("goto", ("label", 2)))
        self.assertEqual(ip.statement("return nothing"), ("return", ("lit", "nothing")))
        self.assertEqual(ip.statement("Core.svec()"), ("call", (("g", "Core", "svec"),)))

    def test_a_literal_is_no_call(self):
        self.assertEqual(ip.statement("Int64(0x1)"), ("atom", ("lit", "Int64(0x1)")))
        self.assertEqual(ip.statement("Tuple(Int64(0x1), true)"), ("atom", ("lit", "Tuple(Int64(0x1), true)")))

    def test_verne_forms_read_as_julia_calls(self):
        self.assertEqual(ip.statement("declare_function f"), ip.statement("Core.define_method(Main, :f)"))

    def test_julia_exprs(self):
        self.assertEqual(ip.statement("$(meta)(:nkw, Int64(0x1))")[0], "expr")

    def test_answers(self):
        codes, error = ip.parse_answer(hexed("top\nslots a,\nMain.f\nreturn %1\nbody\nslots #self#\nreturn nothing\nerror\n"))
        self.assertEqual(codes, [("top", ["a", ""], ["Main.f", "return %1"]), ("body", ["#self#"], ["return nothing"])])
        self.assertTrue(error)
        self.assertIsNone(ip.parse_answer("error"))


class Comparing(unittest.TestCase):
    def test_renumbered_code_is_the_same(self):
        j = code(["tmp"], "latestworld", "Main.f", "_1 = %2(Int64(0x1))", "_1", "return %4")
        v = code([""], "Main.f", "_1 = %1(Int64(0x1))", "_1", "return %3")
        self.assertEqual(len(ip.compare_code(j, v)), 4)

    def test_an_ssa_value_must_name_the_paired_statement(self):
        j = code([], "Main.f", "Main.g", "%1(Int64(0x1))")
        v = code([], "Main.f", "Main.g", "%2(Int64(0x1))")
        self.assertEqual(ip.compare_code(j, v), [(0, 0), (1, 1)])

    def test_an_operand_made_by_a_rejected_statement_is_no_match(self):
        # #1615: the second calls don't pair (their slots can't pair one to one), so the two `%2`s are
        # different values, and `return %2` doesn't match either.
        f = ("g", "Main", "f")

        def raw(k):
            return (["#self#", "", ""], [("call", (f, ("slot", 2))), ("call", (f, ("slot", k))), ("return", ("ssa", 2))])

        self.assertEqual(ip.compare_code(raw(3), raw(2)), [(0, 0)])
        self.assertEqual(ip.compare_code(raw(3), raw(3)), [(0, 0), (1, 1), (2, 2)])

    def test_a_jump_to_a_rejected_statement_falls_through_to_the_next_pair(self):
        # The jump's target pair is dropped in the first round; the check runs again until none drops.
        j = code(["", ""], "goto #3", "_1 = true", "_2 = true", "return %3")
        v = code([""], "goto #3", "_1 = true", "_1 = true", "return %3")
        self.assertEqual(ip.compare_code(j, v), [(0, 0), (1, 1)])

    def test_named_slots_compare_by_name(self):
        self.assertEqual(ip.compare_code(code(["a"], "_1"), code(["b"], "_1")), [])
        self.assertEqual(ip.compare_code(code(["", "a"], "_2"), code(["a"], "_1")), [(0, 0)])

    def test_temporaries_pair_one_to_one(self):
        j = code(["", ""], "_1 = true", "_2 = true")
        v = code([""], "_1 = true", "_1 = true")
        self.assertEqual(len(ip.compare_code(j, v)), 1)

    def test_a_jump_must_land_where_the_others_does(self):
        j = code([], "goto #3", "Main.f", "Main.g", "return nothing")
        v = code([], "goto #2", "Main.f", "Main.g", "return nothing")
        self.assertEqual(len(ip.compare_code(j, v)), 3)
        # Past a statement only Julia has, it lands at the same pair.
        j = code([], "goto #3", "Main.f", "latestworld", "Main.g")
        v = code([], "goto #3", "Main.f", "Main.g")
        self.assertEqual(len(ip.compare_code(j, v)), 3)


class Scoring(unittest.TestCase):
    def test_a_case(self):
        t = ip.Tally()
        p = ip.score_case(t, hexed("top\nslots \nlatestworld\nMain.f\nreturn %2\n"),
                          hexed("top\nslots \nMain.f\nreturn %1\n"), last_only=False)
        self.assertAlmostEqual(p, 2 / 3)
        self.assertEqual(t.julia_gap, {"latestworld": 1})
        self.assertEqual(t.same_slots, 1)

    def test_a_rejected_operand_scores_below_parity(self):
        # #1615's example, as answers: one statement of three matches.
        t = ip.Tally()
        jans = hexed("top\nslots #self#,,\nMain.f(_2)\nMain.f(_3)\nreturn %2\n")
        vans = hexed("top\nslots #self#,,\nMain.f(_2)\nMain.f(_2)\nreturn %2\n")
        self.assertAlmostEqual(ip.score_case(t, jans, vans, last_only=False), 1 / 3)

    def test_only_the_last_statement(self):
        t = ip.Tally()
        both = hexed("top\nslots \nMain.x = Int64(0x1)\nreturn Int64(0x1)\ntop\nslots \nMain.f\nreturn %1\n")
        self.assertEqual(ip.score_case(t, both, both, last_only=True), 1.0)
        self.assertEqual(t.longer, 2)

    def test_verne_refusing_scores_nothing(self):
        t = ip.Tally()
        self.assertEqual(ip.score_case(t, hexed("top\nslots \nreturn nothing\n"), hexed("error\n"), last_only=False), 0.0)
        self.assertEqual(t.refused, 1)

    def test_julia_not_lowering_is_not_scored(self):
        t = ip.Tally()
        self.assertIsNone(ip.score_case(t, "error", hexed("top\nslots \nreturn nothing\n"), last_only=False))
        self.assertEqual((t.cases, t.julia_errors), (0, 1))


if __name__ == "__main__":
    unittest.main()
