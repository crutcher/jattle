"""Tests of tools/python/law_fixtures.py (#843): what it takes for a header, and what it lets pass."""
import pathlib
import tempfile
import unittest

import law_fixtures
from law_fixtures import HeaderError, judge, parse_header

REJECT = "-- expect: reject [TypeMismatch] claim\n-- why: it is false\n"


def error(kind, message="no"):
    return {"kind": kind, "message": message}


def declaration(name, *errors, status="rejected", obligations=()):
    return {"name": name, "status": status, "errors": list(errors), "obligations": list(obligations)}


def module(*declarations, admitted=1, outside=0, stopped=None):
    return {"declaration_reports": list(declarations), "counts": {"admitted": admitted, "errors_outside": outside},
            "stopped": stopped, "verdict": "rejected:user" if declarations or outside or stopped else "accepted"}


class HeaderTest(unittest.TestCase):
    def refused(self, text, words):
        with self.assertRaises(HeaderError) as caught:
            parse_header(text)
        self.assertIn(words, str(caught.exception))

    def test_reads_every_line(self):
        header = parse_header("-- expect: reject [TypeMismatch] claim\n-- also: [DependsOnUnadmitted] user\n"
                              "-- message: expected `a`\n-- why: the first line\n-- and the second.\nfrom M use a\n-- not this\n")
        self.assertEqual(header.refused, {"claim": "TypeMismatch", "user": "DependsOnUnadmitted"})
        self.assertEqual(header.messages, ["expected `a`"])
        self.assertEqual(header.why, "the first line and the second.")

    def test_a_reason_is_required(self):
        self.refused("-- expect: reject [TypeMismatch] claim\nclaim : A\n", "`-- why:`")
        self.refused("-- expect: reject [TypeMismatch] claim\n-- it is false\n", "`-- why:`")
        self.refused("-- expect: reject [TypeMismatch] claim\n-- why:\nclaim : A\n", "no reason")
        self.refused("-- expect: accept\n", "`-- why:`")
        self.refused("-- expect: accept", "no reason")

    def test_the_first_line(self):
        self.refused("claim : A\n", "line 1")
        self.refused("-- expect: reject [TypeMismatch]\n-- why: x\n", "line 1")
        self.refused("-- expect: reject claim\n-- why: x\n", "line 1")

    def test_a_limit_refuses_no_claim(self):
        self.refused("-- expect: reject [ResourceLimit] claim\n-- why: x\n", "doesn't refuse a claim")
        self.refused(REJECT.replace("-- why", "-- also: [HasHoles] b\n-- why"), "doesn't refuse a claim")

    def test_a_mistake_in_the_text_refuses_no_claim(self):
        for kind in ("Parse", "Layout", "NoModule", "Scope", "Unsupported", "NotYetSupported"):
            self.refused(f"-- expect: reject [{kind}] claim\n-- why: x\n", f"[{kind}] doesn't refuse a claim")
            self.refused(REJECT.replace("-- why", f"-- also: [{kind}] b\n-- why"), f"[{kind}] doesn't refuse a claim")

    def test_misplaced_lines(self):
        self.refused("-- expect: accept\n-- also: [Scope] a\n-- why: x\n", "only for a reject")
        self.refused(REJECT.replace("-- why", "-- also: b\n-- why"), "`-- also: [Kind] name`")
        self.refused(REJECT.replace("-- why", "-- also: [Unsolved] claim\n-- why"), "twice")


class JudgeTest(unittest.TestCase):
    def assertWrong(self, header, entry, words):
        told = judge(parse_header(header), entry)
        self.assertEqual(len(told), 1, told)
        self.assertIn(words, told[0])

    def test_as_the_header_says(self):
        self.assertEqual(judge(parse_header(REJECT), module(declaration("claim", error("TypeMismatch"), error("Scope")))), [])

    def test_a_claim_that_passes(self):
        self.assertWrong(REJECT, module(), "`claim` should be refused with [TypeMismatch], and was admitted")

    def test_another_kind(self):
        self.assertWrong(REJECT, module(declaration("claim", error("Scope"))), "was with [Scope]")
        self.assertWrong(REJECT, module(declaration("claim", status="unsolved")), "was with [Unsolved]")

    def test_unsolved(self):
        header = parse_header(REJECT.replace("TypeMismatch", "Unsolved"))
        self.assertEqual(judge(header, module(declaration("claim", status="unsolved"))), [])

    def test_a_refusal_that_the_header_leaves_out(self):
        claim = declaration("claim", error("TypeMismatch"))
        self.assertWrong(REJECT, module(claim, declaration("helper", error("Scope"))), "`helper` was refused with [Scope]")
        self.assertWrong(REJECT, module(claim, declaration("helper", status="has-holes")), "`helper` was refused with [HasHoles]")

    def test_an_error_outside_the_claims(self):
        claim = declaration("claim", error("TypeMismatch"))
        self.assertWrong(REJECT, module(claim, outside=1), "outside any declaration")
        self.assertWrong(REJECT, module(claim, declaration("", error("Scope", "no `Lenz`")), outside=1), "declaration: [Scope] no `Lenz`")
        self.assertWrong(REJECT, module(stopped=error("Parse")), "judged no claim: [Parse]")

    def test_messages(self):
        header = REJECT.replace("-- why", "-- message: found `b`\n-- why")
        self.assertEqual(judge(parse_header(header), module(declaration("claim", error("TypeMismatch", "found\n  `b`, not `a`")))), [])
        self.assertWrong(header, module(declaration("claim", error("TypeMismatch", "found `c`"))), "no error of `claim` says")

    def test_accept(self):
        header = "-- expect: accept\n-- why: x\n"
        self.assertEqual(judge(parse_header(header), module()), [])
        self.assertWrong(header, module(admitted=0), "declares nothing")
        self.assertWrong(header, module(declaration("use", error("Scope"))), "`use` was refused with [Scope]")
        self.assertWrong(header, dict(module(), verdict="accepted:with-axioms"), "accepted:with-axioms")


class RunTest(unittest.TestCase):
    """`run` with a stand-in for AnTT."""

    def setUp(self):
        folder = tempfile.TemporaryDirectory()
        self.addCleanup(folder.cleanup)
        self.crate = pathlib.Path(folder.name)
        for name in ("specs", "lemmas", "laws/accept", "laws/reject"):
            (self.crate / name).mkdir(parents=True)
        (self.crate / "specs" / "Lemmas.antt").write_text("pub mod A\n")
        self.write("reject/False", REJECT)
        self.modules = [dict(module(declaration("claim", error("TypeMismatch"))), name="laws.reject.False", library="laws")]
        real = law_fixtures.check
        self.addCleanup(setattr, law_fixtures, "check", real)
        law_fixtures.check = lambda *_: {"modules": self.modules, "caught": []}

    def write(self, name, text):
        path = self.crate / "laws" / f"{name}.antt"
        path.parent.mkdir(exist_ok=True)
        path.write_text(text)

    def errors(self):
        lines = []
        count = law_fixtures.run(pathlib.Path("antt"), pathlib.Path("lib"), "x", self.crate, out=lines.append)
        errors = [it for it in lines if it.startswith("error: ")]
        self.assertEqual(len(errors), count)
        return "\n".join(errors)

    def test_passes(self):
        self.assertEqual(self.errors(), "")

    def test_a_file_that_antt_did_not_check(self):
        self.modules = []
        self.assertIn("didn't check it", self.errors())

    def test_a_file_out_of_place(self):
        self.write("rejects/False", REJECT)
        self.assertIn("a fixture is laws/accept", self.errors())

    def test_the_folder_and_the_header_disagree(self):
        self.write("accept/False", REJECT)
        self.assertIn("the header says reject, and the file is in laws/accept", self.errors())

    def test_no_fixture(self):
        (self.crate / "laws" / "reject" / "False.antt").unlink()
        self.assertIn("has no fixture", self.errors())

    def test_a_lemma_that_is_refused(self):
        self.modules.append(dict(module(outside=1), name="Rattle.x.specs.Lemmas.A", library="Rattle"))
        self.assertIn("isn't accepted by AnTT alone", self.errors())


if __name__ == "__main__":
    unittest.main()
