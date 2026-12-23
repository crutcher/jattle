"""Tests of tools/shell/lower_probe.sh (#794): that its answers are JuliaLowering's, by the oracle's path.

    python3 -m unittest discover -s tools/python -p '*_test.py'

They need the reference Julia, and are skipped without it.
"""

import os
import subprocess
import tempfile
import unittest

from toolkit import ROOT, have_reference_julia

PROBE = ROOT / "tools/shell/lower_probe.sh"


def probe(*args):
    """The probe's run, with the variable that makes Julia lower with flisp set, which it must ignore."""
    return subprocess.run([str(PROBE), *args], capture_output=True, text=True,
                          env=dict(os.environ, JULIA_USE_FLISP_LOWERING="1"))


class LowerProbeTest(unittest.TestCase):
    def test_a_wrong_command_line_is_refused(self):
        for args in ([], ["--known", "x"], ["-e"], ["--known", "q", "-e", "q"], ["/no/such/file.jl"]):
            self.assertEqual(probe(*args).returncode, 2, args)

    @unittest.skipUnless(have_reference_julia(), "needs the reference Julia on the path")
    def test_each_program_has_its_own_answer(self):
        loop = "for i in 1:3\n    x = i\nend\n"
        with tempfile.NamedTemporaryFile("w", suffix=".jl") as f:
            f.write(loop)
            f.flush()
            # One run, since starting Julia is most of the time. A label starts each program's answer.
            run = probe(f.name, "--known", "x", f.name, "-e", "g(; a=1, a=2)", "-e", "&x",
                        "-e", 'println("L: 100%")', "-e", "x = 1\ny = 2", "-e", "x = ", "-e", "")
            text = run.stdout.replace(f"{f.name}: ", "-e: ")
        self.assertEqual(run.returncode, 0, run.stderr)
        quiet, warned, repeated, invalid, prints, two, unfinished, nothing = text.split("-e: ")[1:]

        # A soft scope warns only when the global exists.
        self.assertTrue(quiet.startswith("L:i,x W: E:-\nCodeInfo("), quiet)
        self.assertTrue(warned.startswith("L:i,x W:x E:-\nwarning: Assignment to `x` in soft scope"), warned)
        # JuliaLowering's words: flisp says `keyword argument "a" repeated in call to "g"`, and `invalid syntax &x`.
        self.assertTrue(repeated.startswith("L: W: E:repeated\nsyntax: repeated keyword argument name\n"), repeated)
        self.assertTrue(invalid.startswith("L: W: E:invalid\nsyntax: invalid syntax: unknown form `&`"), invalid)
        # What the program prints isn't in the answer, and its text comes through as written.
        self.assertTrue(prints.startswith("L: W: E:-\nCodeInfo("), prints)
        self.assertIn('("L: 100%")', prints)
        # Not one whole expression: an error, never an empty answer that looks like a pass.
        self.assertTrue(two.startswith("error\n"), two)
        self.assertTrue(unfinished.startswith("error\n"), unfinished)
        self.assertEqual(nothing, "L: W: E:-\nnothing\n")


if __name__ == "__main__":
    unittest.main()
