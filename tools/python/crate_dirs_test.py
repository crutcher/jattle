"""Tests of tools/python/crate_dirs.py, and the check that no tool writes a crate's path (#778).

    python3 -m unittest discover -s tools/python -p '*_test.py'
"""

import ast
import pathlib
import re
import unittest

import crate_dirs
from toolkit import ROOT


class TopLevelTest(unittest.TestCase):
    def test_flat_and_grouped_layouts(self):
        flat = crate_dirs.top_level([pathlib.Path("crates/nat"), pathlib.Path("crates/nat/laws"), pathlib.Path("tests/driver")])
        self.assertEqual(flat, {"nat": pathlib.PurePosixPath("crates/nat")})
        grouped = crate_dirs.top_level([pathlib.Path("crates/math/nat"), pathlib.Path("crates/math/nat/testing"),
                                        pathlib.Path("crates/verne/eval"), pathlib.Path("crates/verne/eval/driver")])
        self.assertEqual(grouped, {"nat": pathlib.PurePosixPath("crates/math/nat"), "eval": pathlib.PurePosixPath("crates/verne/eval")})

    def test_two_crates_of_one_name_are_refused(self):
        with self.assertRaises(ValueError):
            crate_dirs.top_level([pathlib.Path("crates/math/nat"), pathlib.Path("crates/util/nat")])

    def test_finds_libraries_and_binaries_by_package(self):
        found = {str(package): target for package, target in crate_dirs.crates()}
        self.assertEqual(found.get(crate_dirs.crate_path("nat")), "nat")
        self.assertEqual(found.get("tests/drivers/bigfloat"), "bigfloat_driver_unproved")
        # Two crates are named laws; each is found under its own package.
        self.assertEqual(found.get(crate_dirs.crate_path("nat") + "/laws"), "laws")
        self.assertEqual(found.get(crate_dirs.crate_path("bigint") + "/laws"), "laws")

    def test_every_crate_of_the_repository_is_found(self):
        dirs = crate_dirs.crate_dirs()
        for name in ("nat", "lexer", "eval", "cli", "check", "normalize"):
            self.assertIn(name, dirs)
            self.assertTrue((ROOT / dirs[name] / "src").is_dir(), name)
        self.assertEqual(crate_dirs.label("nat"), f"//{dirs['nat']}:nat")


def written_paths(text, names, kind):
    """Where code (not comments or docstrings) writes a crate's path: `crates/NAME`, a group between
    allowed, or joins "crates" onto a path."""
    pattern = re.compile(r"(?:^|[/\"'\s(])crates/(?:[a-z_]+/)*?(?:%s)(?:[/\"':]|$)" % "|".join(sorted(names)))
    found = []
    if kind == "py":
        tree = ast.parse(text)
        docs = set()
        for node in ast.walk(tree):
            if isinstance(node, (ast.Module, ast.FunctionDef, ast.AsyncFunctionDef, ast.ClassDef)) and node.body:
                first = node.body[0]
                if isinstance(first, ast.Expr) and isinstance(first.value, ast.Constant):
                    docs.add(id(first.value))
        for node in ast.walk(tree):
            if isinstance(node, ast.BinOp) and isinstance(node.op, ast.Div):
                for side in (node.left, node.right):
                    if isinstance(side, ast.Constant) and side.value == "crates":
                        found.append((node.lineno, '/ "crates"'))
            if isinstance(node, ast.Constant) and isinstance(node.value, str) and id(node) not in docs:
                if pattern.search(node.value) or re.search(r"(?:^|/)crates/$", node.value):
                    found.append((node.lineno, node.value[:60]))
    else:
        for i, line in enumerate(text.splitlines(), 1):
            code = re.sub(r"(^|\s)#.*", "", line)
            if pattern.search(code) or re.search(r"crates/\$", code) or re.search(r'"crates",', code):
                found.append((i, code.strip()[:60]))
    return found


class NoWrittenPathsTest(unittest.TestCase):
    # Tests are left out: their sample paths are data, not where the tools look.
    def test_no_tool_writes_a_crates_path(self):
        names = set(crate_dirs.crate_dirs())
        bad = []
        for path in sorted((ROOT / "tools").rglob("*")):
            # crate_dirs.py says where crates are: writing their paths is its job. (move_crates moves them, in TypeScript.)
            if path.suffix not in (".py", ".sh", ".jl") or path.name == "crate_dirs.py" or path.name.endswith("_test.py"):
                continue
            kind = "py" if path.suffix == ".py" else "other"
            for line, what in written_paths(path.read_text(), names, kind):
                bad.append(f"{path.relative_to(ROOT)}:{line}: {what}")
        self.assertEqual(bad, [], "use crate_dirs (tools/python/crate_dirs.py, or tools/typescript/src/crate_dirs.ts in shell and Julia), not a written crates/NAME path")

    def test_the_check_sees_each_way_of_writing_one(self):
        names = {"nat", "eval"}
        self.assertEqual(len(written_paths('x = ROOT / "crates" / name\n', names, "py")), 1)
        self.assertEqual(len(written_paths('x = "//crates/nat:nat"\n', names, "py")), 1)
        self.assertEqual(len(written_paths('x = "crates/math/nat/src"\n', names, "py")), 1)
        self.assertEqual(len(written_paths('x = f"crates/{name}"\n', names, "py")), 1)
        self.assertEqual(written_paths('"""Writes crates/nat/src."""\n# crates/nat\nx = 1\n', names, "py"), [])
        self.assertEqual(len(written_paths('cp -r "$root/crates/$crate/specs" x\n', names, "other")), 1)
        self.assertEqual(written_paths('# from crates/eval\necho ok\n', names, "other"), [])
