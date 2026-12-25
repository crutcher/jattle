"""Tests of tools/shell/julia_probe.sh, with stand-ins for `julia`, so that they need no Julia.

    python3 -m unittest discover -s tools/python -p '*_test.py'
"""

import os
import pathlib
import subprocess
import tempfile
import unittest

from toolkit import ROOT

PROBE = ROOT / "tools/shell/julia_probe.sh"
WANT = (ROOT / "tools/reference_julia").read_text().strip()
FLAGS = (ROOT / "tools/reference_julia_flags").read_text().strip()

# Each answers `-e 'print(VERSION)'` with its version, and any other run with its arguments.
ANSWER = """
[ "$*" = "--startup-file=no -e print(VERSION)" ] && { printf %s "$version"; exit 0; }
echo "$version: $*"
"""
# Julia itself: a first argument `+...` is a file that isn't there.
BINARY = '#!/bin/sh\nversion=VERSION\ncase "$1" in +*) echo "no such file: $1" >&2; exit 1 ;; esac\n' + ANSWER
# juliaup's launcher, whose default is another version.
LAUNCHER = f'#!/bin/sh\nversion=1.12.6\n[ "$1" = "+{WANT}" ] && {{ version={WANT}; shift; }}\n' + ANSWER


def probe(julia, *args):
    with tempfile.TemporaryDirectory() as folder:
        path = pathlib.Path(folder) / "julia"
        path.write_text(julia)
        path.chmod(0o755)
        env = dict(os.environ, PATH=f"{folder}:{os.environ['PATH']}")
        return subprocess.run([str(PROBE), *args], capture_output=True, text=True, env=env)


class JuliaProbeTest(unittest.TestCase):
    def test_the_references_own_binary(self):
        run = probe(BINARY.replace("VERSION", WANT, 1), "-e", "1 + 1")
        self.assertEqual((run.returncode, run.stdout), (0, f"{WANT}: {FLAGS} -e 1 + 1\n"), run.stderr)

    def test_juliaups_launcher_with_another_default(self):
        run = probe(LAUNCHER, "a.jl", "b")
        self.assertEqual((run.returncode, run.stdout), (0, f"{WANT}: {FLAGS} a.jl b\n"), run.stderr)

    def test_the_profiles_flags_come_first(self):
        self.assertEqual(FLAGS.split()[:1], ["-O1"])
        run = probe(BINARY.replace("VERSION", WANT, 1), "-O2", "a.jl")
        self.assertEqual(run.stdout, f"{WANT}: {FLAGS} -O2 a.jl\n", run.stderr)

    def test_the_command_it_would_run(self):
        run = probe(LAUNCHER, "--command")
        self.assertEqual((run.returncode, run.stdout.split("\n")), (0, ["julia", f"+{WANT}", *FLAGS.split(), ""]), run.stderr)

    def test_another_julia_is_refused(self):
        run = probe(BINARY.replace("VERSION", "1.12.6", 1), "-e", "1 + 1")
        self.assertEqual((run.returncode, run.stdout), (1, ""))
        self.assertIn(WANT, run.stderr)


if __name__ == "__main__":
    unittest.main()
