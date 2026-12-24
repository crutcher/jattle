"""Tests of tools/python/crate_size.py, the library half of tools/typescript/src/crate_size.ts: that it finds the crates and counts what a reproof reads.

    python3 -m unittest discover -s tools/python -p '*_test.py'
"""

import pathlib
import unittest

from crate_dirs import crate_path

import crate_size


class CrateSizeTest(unittest.TestCase):
    def test_finds_libraries_and_binaries_by_package(self):
        found = {str(package): target for package, target in crate_size.crates()}
        self.assertEqual(found.get(crate_path("nat")), "nat")
        self.assertEqual(found.get("tests/drivers/bigfloat"), "bigfloat_driver_unproved")
        # Two crates are named laws; each is found under its own package.
        self.assertEqual(found.get(crate_path("nat") + "/laws"), "laws")
        self.assertEqual(found.get(crate_path("bigint") + "/laws"), "laws")

    def test_counts_code_specs_proofs_and_lemmas(self):
        package = pathlib.Path(crate_path("nat"))
        by_hand = 0
        for part, suffix in crate_size.PARTS.items():
            for path in (crate_size.ROOT / package / part).rglob(f"*{suffix}"):
                by_hand += len(path.read_text().splitlines())
        self.assertEqual(crate_size.lines(package), by_hand)
        # The exported lemmas count: they are reproved with the crate.
        lemmas = crate_size.ROOT / package / "lemmas" / "Widths.antt"
        self.assertGreater(crate_size.lines(package), len(lemmas.read_text().splitlines()))


if __name__ == "__main__":
    unittest.main()
