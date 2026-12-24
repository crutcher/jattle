"""Tests of tools/python/crate_docs.py: crate kinds, and what a README must hold.

    python3 -m unittest discover -s tools/python -p '*_test.py'
"""

import pathlib
import unittest

from crate_dirs import crate_path
from unittest import mock

import crate_docs


class KindTest(unittest.TestCase):
    def test_kinds(self):
        nat = pathlib.Path(crate_path("nat"))
        self.assertEqual(crate_docs.kind_of(nat, "nat"), "library")
        self.assertEqual(crate_docs.kind_of(nat / "laws", "laws"), "test package")
        self.assertEqual(crate_docs.kind_of(pathlib.Path("tests/conformance/parser/check"), "parser_conformance"), "test package")
        self.assertEqual(crate_docs.kind_of(pathlib.Path("tests/drivers/nat"), "nat_driver_unproved"), "binary")


class ProblemsTest(unittest.TestCase):
    def check(self, text, package="crates/nat", target="nat"):
        readme = mock.MagicMock()
        readme.exists.return_value = text is not None
        readme.read_text.return_value = text
        root = mock.MagicMock()
        root.__truediv__.return_value.__truediv__.return_value = readme
        with mock.patch.object(crate_docs, "ROOT", root), mock.patch.object(crate_docs, "kind_of", return_value="library"):
            return crate_docs.problems(pathlib.Path(package), target)

    def test_a_complete_library_readme_passes(self):
        text = "# nat: naturals\n\nSummary.\n\n**Use it when** x. **Not for** y.\n\n## How it is checked\n\n## Pitfalls\n"
        self.assertEqual(self.check(text), [])

    def test_missing_parts_are_named(self):
        self.assertEqual(self.check(None), ["no README.md"])
        found = self.check("# natural: numbers\n\n## Pitfalls\n")
        self.assertIn("the title isn't `# nat: what it is`", found)
        self.assertIn("no **Use it when**", found)
        self.assertIn("no ## How it is checked", found)


if __name__ == "__main__":
    unittest.main()


class MarksTest(unittest.TestCase):
    def test_a_marked_root_passes(self):
        self.assertEqual(crate_docs.mark_problems("lexer", "#![total]\n#![never_panics]\n"), [])

    def test_total_with_options_counts(self):
        self.assertEqual(crate_docs.mark_problems("lexer", "#![total(derives)]\n#![never_panics]\n"), [])

    def test_each_missing_mark_is_named(self):
        found = crate_docs.mark_problems("lexer", "#![targets(\"x86_64-linux\")]\n")
        self.assertEqual(len(found), 2)
        self.assertIn("#![total]", found[0])
        self.assertIn("#![never_panics]", found[1])

    def test_a_pending_mark_is_excused(self):
        with mock.patch.dict(crate_docs.PENDING_MARKS, {"pending_crate": ("#![total]",)}):
            self.assertEqual(crate_docs.mark_problems("pending_crate", "#![never_panics]\n"), [])
        self.assertEqual(len(crate_docs.mark_problems("pending_crate", "#![never_panics]\n")), 1)


class ContainersTest(unittest.TestCase):
    def test_crates_and_group_directories_are_containers(self):
        found = crate_docs.containers([pathlib.Path("crates/nat"), pathlib.Path("crates/nat/laws"),
                                       pathlib.Path("crates/verne/eval"), pathlib.Path("tests/driver")])
        self.assertEqual(found, {pathlib.PurePath("crates"): {"nat", "verne"},
                                 pathlib.PurePath("crates/verne"): {"eval"}})

    def test_a_container_readme_links_each_child(self):
        self.assertEqual(crate_docs.container_problems(None, {"nat"}), ["no README.md"])
        self.assertEqual(crate_docs.container_problems("[nat](nat) and [verne](verne/)", {"nat", "verne"}), [])
        self.assertEqual(crate_docs.container_problems("[nat](nat)", {"nat", "eval"}), ["doesn't link eval"])


class UnlistedTest(unittest.TestCase):
    def test_each_library_under_a_group_needs_its_row(self):
        libs = [pathlib.Path("crates/math/nat"), pathlib.Path("crates/math/nat/testing"), pathlib.Path("crates/verne/eval")]
        texts = {"math": "| [nat](nat) | x |", "verne": "| [eval](eval/) | y |"}
        self.assertEqual(crate_docs.unlisted(libs, texts), ["crates/math/README.md doesn't list crates/math/nat/testing"])
        texts["math"] += "\n| [nat_testing](nat/testing) | z |"
        self.assertEqual(crate_docs.unlisted(libs, texts), [])
