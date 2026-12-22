"""Tests of tools/python/generated.py on a directory made for them."""
import pathlib
import sys
import tempfile
import unittest

import generated as g


class GeneratedTest(unittest.TestCase):
    def setUp(self):
        self.dir = tempfile.TemporaryDirectory()
        self.root = pathlib.Path(self.dir.name)
        self.old = g.ROOT
        g.ROOT = self.root
        (self.root / "gen.py").write_text("import pathlib\npathlib.Path('out.txt').write_text('made\\n')\n")

    def tearDown(self):
        g.ROOT = self.old
        self.dir.cleanup()

    def test_current_output(self):
        (self.root / "out.txt").write_text("made\n")
        differ, err = g.check_one([sys.executable, "gen.py"], ["out.txt"])
        self.assertEqual((differ, err), ([], None))

    def test_drift_is_reported_and_the_file_kept(self):
        (self.root / "out.txt").write_text("edited by hand\n")
        differ, err = g.check_one([sys.executable, "gen.py"], ["out.txt"])
        self.assertEqual(differ, ["out.txt"])
        self.assertEqual((self.root / "out.txt").read_text(), "edited by hand\n")

    def test_a_new_output_is_removed_again(self):
        differ, err = g.check_one([sys.executable, "gen.py"], ["out.txt"])
        self.assertEqual(differ, ["out.txt"])
        self.assertFalse((self.root / "out.txt").exists())

    def test_every_listed_output_exists(self):
        g.ROOT = self.old
        for gen, _, outputs, _ in g.GENERATORS:
            self.assertTrue((g.ROOT / gen).exists(), gen)
            for o in outputs:
                self.assertTrue((g.ROOT / o).exists(), o)


if __name__ == "__main__":
    unittest.main()
