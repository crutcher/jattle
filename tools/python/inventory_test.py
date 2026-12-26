"""Tests of inventory.py: the forms' gaps, a statement's verdict, the tables' counts on a small root,
and the reading of the drivers' answers and of stdlib's pins."""

import json
import pathlib
import tempfile
import unittest

import inventory as inv


def write_root(d, stmts, results, files=None):
    """A measured root in D: stmts.tsv and results.tsv from (file, index, line, features) and outcomes."""
    d = pathlib.Path(d)
    with open(d / "stmts.tsv", "w") as s, open(d / "results.tsv", "w") as r:
        for (f, i, line, feats), out in zip(stmts, results):
            cols = [f, "", str(i), str(line), "0", "8", feats]
            s.write("\t".join(cols) + "\n")
            r.write("\t".join(cols + [out]) + "\n")
    for f, text in (files or {}).items():
        (d / f).parent.mkdir(parents=True, exist_ok=True)
        (d / f).write_bytes(text)
    return d


class GapsTest(unittest.TestCase):
    def test_forms_map_to_gaps(self):
        self.assertEqual(inv.gap_of("macro:@doc"), "docstrings")
        self.assertEqual(inv.gap_of("macro:@_foldable_meta"), "annotation macros (`@inline`, `@inbounds`, `@_*_meta`, …)")
        self.assertEqual(inv.gap_of("macro:@big_str"), "string macros (`r\"…\"`, `big\"…\"`, …)")
        self.assertEqual(inv.gap_of("macro:@show"), "other macro calls")
        self.assertEqual(inv.gap_of("sig:where"), "methods with `where` (static parameters)")
        self.assertEqual(inv.gap_of("head:>:"), "supertype tests (`a >: T`)")
        self.assertIsNone(inv.gap_of("head:call"))

    def test_every_gap_names_its_issue(self):
        gaps = set(inv.TABLE.values()) | {inv.gap_of(f"macro:{m}") for m in ("@doc", "@inline", "@eval", "@generated", "@r_str", "@ccall", "@x")}
        missing = {g for g in gaps if g not in inv.ISSUES} - {"adjoint (`x'`)"}
        self.assertEqual(missing, set())
        self.assertEqual(inv.issue_of("adjoint (`x'`)"), "none filed")
        self.assertTrue(inv.LIFTED <= set(inv.ISSUES))


class ClassifyTest(unittest.TestCase):
    def test_lowers(self):
        self.assertEqual(inv.classify(["head:call"], "lowers"), (True, [], []))

    def test_a_foreign_call_that_lowers_is_stopped(self):
        ok, gaps, _ = inv.classify(["call:ccall"], "lowers")
        self.assertFalse(ok)
        self.assertEqual(gaps, ["foreign calls (`ccall`, `@ccall`, `cglobal`, `llvmcall`)"])

    def test_gaps_in_reading_order_without_lifted_ones(self):
        ok, gaps, raw = inv.classify(["sig:anon", "macro:@doc", "sig:where", "macro:@doc"], "refused")
        self.assertFalse(ok)
        self.assertEqual(gaps, ["docstrings", "methods with `where` (static parameters)"])
        self.assertEqual(raw[0], "unnamed parameters (`::Type{T}`)")

    def test_refused_with_no_gap_is_unclassified(self):
        self.assertEqual(inv.classify(["sig:anon"], "refused-body")[1], ["unclassified"])
        self.assertEqual(inv.classify([], "timeout")[1], ["lowering timeout"])
        self.assertEqual(inv.classify(["head:module"], "module")[1], ["modules"])


class PackagesTest(unittest.TestCase):
    def test_package_of(self):
        self.assertEqual(inv.package_of("stdlib/Dates/src/types.jl"), "Dates")
        self.assertEqual(inv.package_of("stdlib/Pkg/src/Registry/registry.jl"), "Pkg")
        self.assertEqual(inv.package_of("base/array.jl"), "base/")
        self.assertEqual(inv.package_of("base/compiler/ssair/ir.jl"), "base/compiler/")

    def test_source_of(self):
        src = {"packages": {"Dates": "in-tree", "Statistics": "external"},
               "external": {"Statistics": {"sha": "59c5fece0f641364caf14f91e7d18afc3b33403d",
                                           "url": "https://github.com/JuliaStats/Statistics.jl.git"}}}
        self.assertEqual(inv.source_of("Dates", src), "in-tree")
        self.assertEqual(inv.source_of("Statistics", src), "[`59c5fece0f`](https://github.com/JuliaStats/Statistics.jl/tree/"
                                                           "59c5fece0f641364caf14f91e7d18afc3b33403d)")

    def test_parse_version(self):
        text = ("STATISTICS_BRANCH = master\nSTATISTICS_SHA1 = 59c5fece0f641364caf14f91e7d18afc3b33403d\n"
                "STATISTICS_GIT_URL := https://github.com/JuliaStats/Statistics.jl.git\n"
                "STATISTICS_TAR_URL = https://api.github.com/repos/JuliaStats/Statistics.jl/tarball/$1\n")
        self.assertEqual(inv.parse_version(text), {"branch": "master", "sha": "59c5fece0f641364caf14f91e7d18afc3b33403d",
                                                   "url": "https://github.com/JuliaStats/Statistics.jl.git"})


class OutcomeTest(unittest.TestCase):
    def test_outcomes(self):
        hx = lambda s: s.encode().hex()
        self.assertEqual(inv.outcome(hx("top\nslots \nreturn 1\n")), "lowers")
        self.assertEqual(inv.outcome(hx("top\nslots \nunreachable\nreturn nothing\n")), "refused")
        self.assertEqual(inv.outcome(hx("top\nslots \nreturn 1\nbody\nslots x\nunreachable\n")), "refused-body")
        self.assertEqual(inv.outcome("error"), "error")
        self.assertEqual(inv.outcome("zz"), "bad-output")


class AnalysisTest(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        stmts = [
            ("stdlib/A/src/a.jl", 1, 1, "head:call"),
            ("stdlib/A/src/a.jl", 2, 2, "macro:@doc"),
            ("stdlib/A/src/a.jl", 3, 3, "macro:@doc sig:where"),
            ("stdlib/B/src/b.jl", 1, 1, "head:call"),
            ("stdlib/B/src/c.jl", 1, 1, "sig:where"),
        ]
        out = ["lowers", "refused", "refused", "lowers", "refused-body"]
        files = {"stdlib/A/src/a.jl": b"include(\"x.jl\")" + b" " * 30, "stdlib/B/src/b.jl": b"f(1)", "stdlib/B/src/c.jl": b""}
        self.a = inv.Analysis(*inv.load(write_root(self.tmp.name, stmts, out, files)))

    def tearDown(self):
        self.tmp.cleanup()

    def test_counts(self):
        a = self.a
        self.assertEqual((len(a.rows), a.lower()), (5, 2))
        self.assertEqual(a.alone, {"docstrings": 1, "methods with `where` (static parameters)": 1})
        self.assertEqual(a.gaps(), [("methods with `where` (static parameters)", 2, 2, 1, 1, "#1519"),
                                    ("docstrings", 1, 2, 2, 1, "#2076")])
        self.assertTrue(a.rows[0]["include"])

    def test_greedy(self):
        self.assertEqual(self.a.greedy(), [
            (1, "docstrings", 1, 3, 1),
            (2, "methods with `where` (static parameters)", 2, 5, 3),
        ])

    def test_per_file_and_package(self):
        self.assertEqual(self.a.per_file(), [("stdlib/A/src/a.jl", 3, 1, 2, "docstrings"),
                                             ("stdlib/B/src/b.jl", 1, 1, None, "loads"),
                                             ("stdlib/B/src/c.jl", 1, 0, 1, "methods with `where` (static parameters)")])
        self.assertEqual(self.a.per_package(), [("A", 1, 3, 1, 0), ("B", 2, 2, 1, 1)])

    def test_markdown_has_each_table(self):
        md = inv.markdown(self.a)
        for head in ("## Every gap", "## Alone", "## Greedy", "## Every package or folder", "## Every file"):
            self.assertIn(head, md)



class CoverageTest(unittest.TestCase):
    ROOTS = (("base", [("base/a.jl", 1, 1, "macro:@doc"), ("base/a.jl", 2, 2, "head:call"),
                       ("base/x/b.jl", 1, 1, "macro:@doc sig:where")],
              ["refused", "lowers", "refused"],
              {"julia": "1.14.0-rc1", "verne": "abc", "measured": "2026-12-26", "module": "Base",
               "sources": {"julia_ref": "31c5"}}),
             ("stdlib", [("stdlib/P/src/p.jl", 1, 1, "sig:where")], ["refused-body"],
              {"julia": "1.14.0-rc1", "verne": "abc", "measured": "2026-12-25", "module": "Main",
               "sources": {"julia_ref": "31c5", "packages": {"P": "in-tree"},
                           "not_measured": {"Q": "no src/ at the pin"}}}))

    def export(self, codes=None):
        with tempfile.TemporaryDirectory() as t:
            old, inv.BUILD = inv.BUILD, pathlib.Path(t)
            inv.CODES.update(codes or {})
            try:
                for root, stmts, out, meta in self.ROOTS:
                    d = inv.BUILD / root
                    d.mkdir()
                    write_root(d, stmts, out)
                    (d / "meta.json").write_text(json.dumps(meta))
                return inv.coverage(["base", "stdlib"])
            finally:
                inv.BUILD = old
                inv.CODES.clear()

    def test_export(self):
        c = self.export()
        self.assertEqual((c["measured"], c["verne"], c["julia"], c["julia_commit"]), ("2026-12-26", "abc", "1.14.0-rc1", "31c5"))
        self.assertEqual(c["gaps"], [["docstrings", "#2076"], ["methods with `where` (static parameters)", "#1519"]])
        # each file's gaps: the gap's index and the statements it stops there, most first
        self.assertEqual(c["files"], [["base", "base/", "base/a.jl", 2, 1, [[0, 1]]],
                                      ["base", "base/x/", "base/x/b.jl", 1, 0, [[0, 1], [1, 1]]],
                                      ["stdlib", "P", "stdlib/P/src/p.jl", 1, 0, [[1, 1]]]])
        self.assertEqual(c["roots"]["stdlib"], {"module": "Main", "packages": {"P": "in-tree"},
                                                "not_measured": {"Q": "no src/ at the pin"}})

    def test_dump_is_a_line_a_file_and_reads_back(self):
        c = self.export()
        text = inv.dump_coverage(c)
        self.assertEqual(json.loads(text), c)
        self.assertEqual(len(text.splitlines()), 1 + len(c["gaps"]) + len(c["files"]))

    def test_a_gap_with_a_refusal_code_carries_it(self):
        c = self.export({"docstrings": "R7"})
        self.assertEqual(c["gaps"], [["docstrings", "#2076", "R7"], ["methods with `where` (static parameters)", "#1519"]])

if __name__ == "__main__":
    unittest.main()
