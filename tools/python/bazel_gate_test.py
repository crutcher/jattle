"""Tests of tools/bazel, the Bazel slot gate, with a stand-in for Bazel and a home of its own: on a
machine with no ~/.cache/verne (a new one, or an agent's elsewhere, #1463) it makes the slot directory
and lets two builds run at once, without failing.

    python3 -m unittest discover -s tools/python -p '*_test.py'
"""

import fcntl
import os
import pathlib
import subprocess
import tempfile
import unittest

from toolkit import ROOT

GATE = ROOT / "tools/bazel"
# Bazel's stand-in says which slot it ran in.
BAZEL = '#!/bin/sh\necho "slot ${VERNE_BAZEL_SLOT:-none}: $*"\n'


class BazelGateTest(unittest.TestCase):
    def setUp(self):
        folder = tempfile.TemporaryDirectory()
        self.addCleanup(folder.cleanup)
        self.home = pathlib.Path(folder.name)
        self.bazel = self.home / "bazel"
        self.bazel.write_text(BAZEL)
        self.bazel.chmod(0o755)
        self.slots = self.home / ".cache/verne/bazel-slots"

    def gate(self, *args, timeout=None):
        env = {k: v for k, v in os.environ.items() if not k.startswith("VERNE_BAZEL_SLOT")}
        env.update(HOME=str(self.home), BAZEL_REAL=str(self.bazel))
        return subprocess.run([str(GATE), *args], capture_output=True, text=True, env=env, timeout=timeout)

    def hold(self, i):
        """Takes slot i as a running build would, until the test ends."""
        f = open(self.slots / f"slot.{i}", "w")
        self.addCleanup(f.close)
        fcntl.flock(f, fcntl.LOCK_EX | fcntl.LOCK_NB)

    def test_no_slot_directory_is_made_and_the_build_runs(self):
        self.assertFalse((self.home / ".cache").exists())
        run = self.gate("build", "//x")
        self.assertEqual((run.returncode, run.stdout, run.stderr), (0, "slot 0: build //x\n", ""))
        self.assertTrue(self.slots.is_dir())
        self.assertFalse((self.slots / "slots").exists())

    def test_with_no_count_set_two_run_at_once(self):
        self.slots.mkdir(parents=True)
        self.hold(0)
        self.assertEqual(self.gate("test", "//x").stdout, "slot 1: test //x\n")
        self.hold(1)
        with self.assertRaises(subprocess.TimeoutExpired) as waited:
            self.gate("build", "//x", timeout=1.5)
        self.assertIn(b"2 Bazel builds are running; waiting for a slot", waited.exception.stderr)

    def test_other_commands_pass_without_a_slot(self):
        run = self.gate("info")
        self.assertEqual((run.returncode, run.stdout), (0, "slot none: info\n"))
        self.assertFalse((self.home / ".cache").exists())


if __name__ == "__main__":
    unittest.main()
