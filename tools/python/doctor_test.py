"""Tests of tools/shell/doctor.sh, on a path of stand-ins, so that they need none of the tools it looks
for and see none of this machine's.

    python3 -m unittest discover -s tools/python -p '*_test.py'
"""

import json
import os
import pathlib
import re
import shutil
import subprocess
import sys
import tempfile
import unittest

from toolkit import ROOT

DOCTOR = ROOT / "tools/shell/doctor.sh"
WANT = (ROOT / "tools/reference_julia").read_text().strip()
NO_JULIA = "no items whose acceptance compares with Julia (difftests, conformance)"
NO_PROBES = "no limit probes (tools/shell/probe.sh's memory caps)"

# What doctor.sh runs from the machine itself; everything it looks for is a stand-in.
UTILITIES = ["bash", "sh", "cat", "grep", "sed", "awk", "tr", "head", "tail", "readlink", "basename", "dirname",
             "flock"]
PIN = re.search(r"^\| Commit \| `([0-9a-f]{40})`", (ROOT / "docs/TOOLCHAIN.md").read_text(), re.M).group(1)

# Each answers `-e 'print(VERSION)'` with its version, as julia_probe_test.py's do.
ANSWER = '[ "$*" = "--startup-file=no -e print(VERSION)" ] && { printf %s "$version"; exit 0; }\nexit 1\n'
JULIA = '#!/bin/sh\nversion=VERSION\ncase "$1" in +*) exit 1 ;; esac\n' + ANSWER
LAUNCHER = f'#!/bin/sh\nversion=1.12.6\n[ "$1" = "+{WANT}" ] && {{ version={WANT}; shift; }}\n' + ANSWER
SYSTEMCTL = '#!/bin/sh\ncase "$*" in *is-system-running*) echo running ;; *ControlGroup*) echo /user ;; esac\n'


class Machine:
    """A home, a Rattle checkout and a path of stand-ins, which a test then takes pieces from."""

    def __init__(self, folder):
        self.folder = pathlib.Path(folder)
        self.home = self.folder / "home"
        self.bin = self.folder / "bin"
        self.rattle = self.folder / "rattle/rattle"
        self.cgroups = self.folder / "cgroup"
        for d in (self.home, self.bin, self.rattle / "build", self.cgroups / "user"):
            d.mkdir(parents=True)
        for name in UTILITIES:
            (self.bin / name).symlink_to(shutil.which(name))
        (self.bin / "python3").symlink_to(sys.executable)
        (self.rattle / "MODULE.bazel").write_text('module(name = "rattle")\n')
        self.tool(self.rattle / "build/rattle", "#!/bin/sh\n")
        (self.home / ".bazelrc").write_text(f"common --override_module=rattle={self.rattle}\n")
        (self.cgroups / "user/cgroup.controllers").write_text("cpu memory pids\n")
        # git's one use is the Rattle checkout's commit: the pin.
        self.tool(self.bin / "git", f"#!/bin/sh\necho {PIN}\n")
        self.tool(self.bin / "bazelisk", "#!/bin/sh\n")
        (self.bin / "bazel").symlink_to(self.bin / "bazelisk")
        self.tool(self.bin / "bun", "#!/bin/sh\necho 1.4.0\n")
        self.tool(self.bin / "julia", JULIA.replace("VERSION", WANT, 1))
        self.tool(self.bin / "systemd-run", "#!/bin/sh\n")
        self.tool(self.bin / "systemctl", SYSTEMCTL)
        self.tool(self.bin / "gh", "#!/bin/sh\n")
        self.tool(self.bin / "kache", "#!/bin/sh\necho kache 1.2.1\n")

    @staticmethod
    def tool(path, text):
        path.write_text(text)
        path.chmod(0o755)

    def run(self, *args):
        env = {k: v for k, v in os.environ.items()
               if k not in ("JULIA", "JULIAUP_DEPOT_PATH", "VERNE_BAZEL_SLOTS", "VERNE_BAZEL_SLOT_DIR")}
        env.update(PATH=str(self.bin), HOME=str(self.home), VERNE_DOCTOR_CGROUP_ROOT=str(self.cgroups))
        return subprocess.run([str(DOCTOR), *args], capture_output=True, text=True, env=env)

    def report(self):
        run = self.run("--json")
        return run.returncode, json.loads(run.stdout)


def states(report):
    return {t["name"]: t["state"] for t in report["tools"]}


class DoctorTest(unittest.TestCase):
    def setUp(self):
        folder = tempfile.TemporaryDirectory()
        self.addCleanup(folder.cleanup)
        self.machine = Machine(folder.name)

    def test_everything_present(self):
        code, report = self.machine.report()
        self.assertEqual(code, 0)
        self.assertTrue(report["ok"])
        self.assertEqual(report["except"], [])
        # The row files' merge driver is the real clone's git config, set or not (#1742).
        self.assertIn(states(report).pop("row merge"), ("ok", "absent"))
        rest = {n: s for n, s in states(report).items() if n != "row merge"}
        self.assertEqual({n: s for n, s in rest.items() if s != "ok"}, {"bazel slots": "absent"})

    def test_the_plain_report_says_the_same(self):
        run = self.machine.run()
        self.assertEqual(run.returncode, 0, run.stderr)
        self.assertIn("may claim: claim:any items", run.stdout)
        self.assertNotIn("except:", run.stdout)
        self.assertRegex(run.stdout, r"\n  ok +julia +Julia " + WANT.replace(".", r"\.") + " as julia,")

    def test_no_julia_gates_the_julia_items(self):
        (self.machine.bin / "julia").unlink()
        code, report = self.machine.report()
        self.assertEqual((code, states(report)["julia"], report["except"]), (0, "missing", [NO_JULIA]))
        self.assertIn(f"  except: {NO_JULIA}\n", self.machine.run().stdout)

    def test_another_julia_gates_the_julia_items(self):
        self.machine.tool(self.machine.bin / "julia", JULIA.replace("VERSION", "1.12.6", 1))
        code, report = self.machine.report()
        self.assertEqual((code, report["except"]), (0, [NO_JULIA]))

    def test_juliaups_launcher_with_another_default(self):
        self.machine.tool(self.machine.bin / "julia", LAUNCHER)
        code, report = self.machine.report()
        self.assertEqual((code, states(report)["julia"], report["except"]), (0, "ok", []))

    def test_no_systemd_run_means_no_limit_probes(self):
        (self.machine.bin / "systemd-run").unlink()
        code, report = self.machine.report()
        self.assertEqual((code, report["except"]), (0, [NO_PROBES]))

    def test_no_memory_controller_means_no_limit_probes(self):
        (self.machine.cgroups / "user/cgroup.controllers").write_text("cpu pids\n")
        code, report = self.machine.report()
        self.assertEqual((code, report["except"]), (0, [NO_PROBES]))

    def test_no_kache_loses_nothing(self):
        (self.machine.bin / "kache").unlink()
        code, report = self.machine.report()
        self.assertEqual((code, states(report)["kache"], report["except"]), (0, "absent", []))

    def test_a_missing_required_tool_fails(self):
        for name in ("bun", "python3", "flock"):
            with self.subTest(name):
                tool = self.machine.bin / name
                target = tool.resolve() if tool.is_symlink() else None
                tool.unlink()
                code, report = self.machine.report()
                self.assertEqual((code, report["ok"], states(report)[name]), (1, False, "missing"))
                self.assertEqual(report["may_claim"], "nothing until the required tools are present")
                self.assertEqual(report["except"], [])
                if target:
                    tool.symlink_to(target)
                else:
                    self.machine.tool(tool, "#!/bin/sh\necho 1.4.0\n")

    def test_bazel_that_isnt_bazelisk_fails(self):
        (self.machine.bin / "bazel").unlink()
        (self.machine.bin / "bazelisk").unlink()
        self.machine.tool(self.machine.bin / "bazel", "#!/bin/sh\n")
        code, report = self.machine.report()
        self.assertEqual((code, states(report)["bazel"]), (1, "missing"))

    def test_rattle_without_a_compiler_fails(self):
        (self.machine.rattle / "build/rattle").unlink()
        code, report = self.machine.report()
        self.assertEqual((code, states(report)["rattle"]), (1, "missing"))

    def test_rattle_off_its_pin_fails(self):
        self.machine.tool(self.machine.bin / "git", "#!/bin/sh\necho 0123456789abcdef0123456789abcdef01234567\n")
        code, report = self.machine.report()
        rattle = next(t for t in report["tools"] if t["name"] == "rattle")
        self.assertEqual((code, rattle["state"]), (1, "missing"))
        self.assertIn(f"not the pin {PIN}", rattle["detail"])

    def test_rattle_override_is_read_from_bazelrc(self):
        (self.machine.home / ".bazelrc").write_text("common --override_module=rattle=/nowhere/rattle\n")
        code, report = self.machine.report()
        rattle = next(t for t in report["tools"] if t["name"] == "rattle")
        self.assertEqual((code, rattle["state"]), (1, "missing"))
        self.assertIn("/nowhere/rattle", rattle["detail"])

    def test_slot_directory_is_read_not_made(self):
        slots = self.machine.home / ".cache/verne/bazel-slots"
        self.machine.report()
        self.assertFalse(slots.exists())
        slots.mkdir(parents=True)
        (slots / "slots").write_text("3\n")
        code, report = self.machine.report()
        detail = next(t for t in report["tools"] if t["name"] == "bazel slots")["detail"]
        self.assertEqual((code, detail), (0, "~/.cache/verne/bazel-slots: 3 at once (tools/shell/bazel_slots.sh sets it)"))


if __name__ == "__main__":
    unittest.main()
