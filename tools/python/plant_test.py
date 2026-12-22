"""Tests of tools/python/plant.py (#650), in a temporary root."""
import json
import os
import pathlib
import subprocess
import tempfile
import unittest

import plant


class PlantTest(unittest.TestCase):
    def setUp(self):
        self.root = pathlib.Path(tempfile.mkdtemp())
        (self.root / "a.txt").write_text("x = 1\ny = 2\n")
        (self.root / "b.txt").write_text("z = 3\n")
        self.lines = []

    def spec(self, plants, check="grep -q 'x = 1' a.txt", caught_if=None):
        return {"check": check, "caught_if": caught_if, "plants": plants}

    def run_plants(self, spec, only=None):
        return plant.run(self.root, spec, only, out=self.lines.append)

    def test_caught_by_failure_and_restored(self):
        r = self.run_plants(self.spec([{"name": "x", "edits": [{"file": "a.txt", "old": "x = 1", "new": "x = 9"}]}]))
        self.assertEqual([(n, ok) for n, ok, _ in r], [("x", True)])
        self.assertEqual((self.root / "a.txt").read_text(), "x = 1\ny = 2\n")
        self.assertFalse((self.root / plant.LOCK).exists())

    def test_survivor_is_reported(self):
        r = self.run_plants(self.spec([{"name": "y", "edits": [{"file": "a.txt", "old": "y = 2", "new": "y = 9"}]}]))
        self.assertEqual([(n, ok) for n, ok, _ in r], [("y", False)])
        self.assertIn("SURVIVED y", self.lines[0])

    def test_caught_if_regex_and_plants_one_at_a_time(self):
        plants = [{"name": "x", "edits": [{"file": "a.txt", "old": "x = 1", "new": "x = 9"}]},
                  {"name": "z", "edits": [{"file": "b.txt", "old": "z = 3", "new": "z = 9"}]}]
        # Caught when both files show a 9: never, since only one plant is in at a time.
        r = self.run_plants(self.spec(plants, check="cat a.txt b.txt", caught_if=r"x = 9[\s\S]*z = 9"))
        self.assertEqual([ok for _, ok, _ in r], [False, False])
        r = self.run_plants(self.spec(plants, check="cat a.txt b.txt", caught_if=r"= 9"))
        self.assertEqual([ok for _, ok, _ in r], [True, True])

    def test_text_not_once_plants_nothing(self):
        (self.root / "a.txt").write_text("x = 1\nx = 1\n")
        with self.assertRaises(plant.PlantError):
            self.run_plants(self.spec([{"name": "x", "edits": [{"file": "a.txt", "old": "x = 1", "new": "x = 9"}]}]))
        self.assertEqual((self.root / "a.txt").read_text(), "x = 1\nx = 1\n")

    def test_a_live_lock_refuses(self):
        lock = self.root / plant.LOCK
        lock.parent.mkdir(parents=True)
        lock.write_text(json.dumps({"pid": os.getppid(), "backups": "", "files": []}))
        with self.assertRaises(plant.PlantError):
            self.run_plants(self.spec([{"name": "x", "edits": [{"file": "a.txt", "old": "x = 1", "new": "x = 9"}]}]))

    def test_a_dead_runs_files_are_restored_first(self):
        # A run killed with its plant in: a.txt planted, its backup and lock left behind.
        backup = self.root / "a.bak"
        backup.write_text("x = 1\ny = 2\n")
        (self.root / "a.txt").write_text("x = 9\ny = 2\n")
        dead = subprocess.Popen(["true"])
        dead.wait()
        lock = self.root / plant.LOCK
        lock.parent.mkdir(parents=True)
        lock.write_text(json.dumps({"pid": dead.pid, "backups": "", "files": [{"file": str(self.root / "a.txt"), "backup": str(backup)}]}))
        r = self.run_plants(self.spec([{"name": "z", "edits": [{"file": "b.txt", "old": "z = 3", "new": "z = 9"}]}], check="false"))
        self.assertEqual([ok for _, ok, _ in r], [True])
        self.assertEqual((self.root / "a.txt").read_text(), "x = 1\ny = 2\n")

    def test_interrupt_restores(self):
        with self.assertRaises(KeyboardInterrupt):
            with plant.Planting(self.root, ["a.txt"]):
                plant.apply(self.root, [{"file": "a.txt", "old": "x = 1", "new": "x = 9"}])
                raise KeyboardInterrupt
        self.assertEqual((self.root / "a.txt").read_text(), "x = 1\ny = 2\n")
        self.assertFalse((self.root / plant.LOCK).exists())

    def test_python_restore_clears_bytecode(self):
        (self.root / "m.py").write_text("V = 1\n")
        cache = self.root / "__pycache__"
        cache.mkdir()
        (cache / "m.cpython.pyc").write_bytes(b"planted")
        self.run_plants(self.spec([{"name": "v", "edits": [{"file": "m.py", "old": "V = 1", "new": "V = 2"}]}], check="false"))
        self.assertFalse(cache.exists())
        self.assertEqual((self.root / "m.py").read_text(), "V = 1\n")

    def test_inline_plant_takes_the_whole_command(self):
        # The command's first word isn't taken for the plants file: `true` survives, `false` catches.
        args = ["--file", "a.txt", "--old", "x = 1", "--new", "x = 9", "--"]
        self.assertEqual(plant.main(args + ["true"], root=self.root), 1)
        self.assertEqual(plant.main(args + ["grep", "-q", "'x = 1'", "a.txt"], root=self.root), 0)
        self.assertEqual(plant.main(args + ["grep", "-q", "'y = 2'", "a.txt"], root=self.root), 1)
        self.assertEqual((self.root / "a.txt").read_text(), "x = 1\ny = 2\n")


if __name__ == "__main__":
    unittest.main()
