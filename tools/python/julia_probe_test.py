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


def probe(julia, *args, home=None, env=None):
    """Runs the probe with `julia` first on the path, and a home with no juliaup in it (or `home`, a
    function that fills the home and returns nothing)."""
    with tempfile.TemporaryDirectory() as folder:
        bin = pathlib.Path(folder) / "bin"
        bin.mkdir()
        if julia is not None:
            path = bin / "julia"
            path.write_text(julia)
            path.chmod(0o755)
        if home is not None:
            home(pathlib.Path(folder))
        keep = {k: v for k, v in os.environ.items() if k not in ("JULIA", "JULIAUP_HOME", "JULIAUP_DEPOT_PATH")}
        run_env = dict(keep, PATH=f"{bin}:/usr/bin:/bin", HOME=folder, **(env or {}))
        run = subprocess.run([str(PROBE), *args], capture_output=True, text=True, env=run_env)
        run.stdout = run.stdout.replace(folder, "HOME")
        return run


def tool(path, text):
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(text)
    path.chmod(0o755)


# The reference's own binary as juliaup keeps it: it also says where it is.
OWN = f'#!/bin/sh\nversion={WANT}\n[ "$*" = "--startup-file=no -e print(Sys.BINDIR)" ] && {{ printf %s "$(dirname "$0")"; exit 0; }}\n' + ANSWER
DEPOT = f".julia/juliaup/julia-{WANT}+0.x64.linux.gnu/bin"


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

    def test_the_callers_variables_that_change_answers_are_cleared(self):
        names = ("JULIA_USE_FLISP_LOWERING", "JULIA_PROJECT", "JULIA_LOAD_PATH")
        # This stand-in also prints whichever of them it sees.
        julia = BINARY.replace("VERSION", WANT, 1) + f'env | grep -E "^({"|".join(names)})=" || true\n'
        run = probe(julia, "-e", "1 + 1", env=dict.fromkeys(names, "1"))
        self.assertEqual((run.returncode, run.stdout), (0, f"{WANT}: {FLAGS} -e 1 + 1\n"), run.stderr)

    def test_another_julia_is_refused(self):
        run = probe(BINARY.replace("VERSION", "1.12.6", 1), "-e", "1 + 1")
        self.assertEqual((run.returncode, run.stdout), (1, ""))
        self.assertIn(WANT, run.stderr)

    def test_every_place_tried_is_named(self):
        run = probe(BINARY.replace("VERSION", "1.12.6", 1), "--command")
        self.assertEqual(run.returncode, 1)
        self.assertIn("julia: Julia 1.12.6", run.stderr)
        self.assertIn(f"julia +{WANT}: no run", run.stderr)

    def test_no_julia_on_the_path_and_juliaups_launcher_in_the_home(self):
        run = probe(None, "a.jl", home=lambda home: tool(home / ".juliaup/bin/julia", LAUNCHER))
        self.assertEqual((run.returncode, run.stdout), (0, f"{WANT}: {FLAGS} a.jl\n"), run.stderr)

    def test_no_launcher_and_juliaups_own_copy_of_the_version(self):
        run = probe(BINARY.replace("VERSION", "1.12.6", 1), "--command", home=lambda home: tool(home / DEPOT / "julia", OWN))
        self.assertEqual((run.returncode, run.stdout.split("\n")), (0, [f"HOME/{DEPOT}/julia", *FLAGS.split(), ""]), run.stderr)

    def test_julia_named_in_the_environment_comes_first(self):
        with tempfile.TemporaryDirectory() as other:
            named = pathlib.Path(other) / "myjulia"
            tool(named, BINARY.replace("VERSION", WANT, 1))
            run = probe(BINARY.replace("VERSION", "1.12.6", 1), "--command", env={"JULIA": str(named)})
            self.assertEqual((run.returncode, run.stdout.split("\n")[0]), (0, str(named)), run.stderr)

    def test_the_binarys_directory(self):
        run = probe(None, "--bindir", home=lambda home: tool(home / DEPOT / "julia", OWN))
        self.assertEqual((run.returncode, run.stdout), (0, f"HOME/{DEPOT}\n"), run.stderr)


if __name__ == "__main__":
    unittest.main()
