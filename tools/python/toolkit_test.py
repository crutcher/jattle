"""Tests of tools/python/toolkit.py."""
import pathlib
import tempfile
import unittest

import toolkit


class ToolkitTest(unittest.TestCase):
    def test_root_holds_the_tools(self):
        self.assertTrue((toolkit.ROOT / "tools" / "python" / "toolkit.py").is_file())

    def test_reference_julia_is_a_version(self):
        self.assertRegex(toolkit.reference_julia(), r"^\d+\.\d+\.\d+")

    def test_the_reference_profiles_command_line(self):
        self.assertEqual(toolkit.reference_flags(), ["-O1", "--startup-file=no"])
        self.assertEqual(toolkit.julia_command("a.jl", julia="j"), ["j", "-O1", "--startup-file=no", "a.jl"])

    def test_rattle_enum(self):
        with tempfile.TemporaryDirectory() as d:
            p = pathlib.Path(d) / "x.rt"
            p.write_text("/// doc\npub enum Kind {\n    /// a\n    Alpha,\n    Beta(u32),\n    Gamma,\n}\n\npub enum Other {\n    X,\n}\n")
            self.assertEqual(toolkit.rattle_enum(p, "Kind"), [("Alpha", ""), ("Beta", "(u32)"), ("Gamma", "")])
            self.assertEqual(toolkit.rattle_variants(p, "Other"), ["X"])
            with self.assertRaises(ValueError):
                toolkit.rattle_enum(p, "Missing")

    def test_spec_project_follows_the_environment(self):
        import os
        old = os.environ.get("SPEC_PROJECT")
        os.environ["SPEC_PROJECT"] = "/tmp/somewhere"
        try:
            self.assertEqual(str(toolkit.spec_project()), "/tmp/somewhere")
        finally:
            if old is None:
                del os.environ["SPEC_PROJECT"]
            else:
                os.environ["SPEC_PROJECT"] = old

    def test_require_stops_without_the_reference(self):
        with self.assertRaises(SystemExit):
            toolkit.require_reference_julia("/nonexistent/julia")

    def test_find_julia_keeps_a_named_julia_and_asks_the_finder_otherwise(self):
        import os
        import subprocess
        import sys
        folder = str(pathlib.Path(toolkit.__file__).parent)
        script = "import toolkit; print(toolkit.find_julia())"

        def found(env):
            return subprocess.run([sys.executable, "-c", script], capture_output=True, text=True, cwd=folder, env=env).stdout.strip()

        # `JULIA` in the environment is taken as given, the reference or not.
        self.assertEqual(found(dict(os.environ, JULIA="/nonexistent/julia")), "/nonexistent/julia")
        # With no `julia` anywhere the finder looks, the plain name stays, for the error to name.
        with tempfile.TemporaryDirectory() as home:
            bare = {"PATH": "/usr/bin:/bin", "HOME": home}
            self.assertEqual(found(bare), "julia")
            # A reference Julia where juliaup would keep it is found, off the path.
            want = toolkit.reference_julia()
            bindir = pathlib.Path(home) / ".julia" / "juliaup" / f"julia-{want}+0.x64.linux.gnu" / "bin"
            bindir.mkdir(parents=True)
            fake = bindir / "julia"
            fake.write_text(f'#!/bin/sh\ncase "$*" in *VERSION*) printf %s {want} ;; *BINDIR*) printf %s "$(dirname "$0")" ;; esac\n')
            fake.chmod(0o755)
            self.assertEqual(found(bare), str(fake))

    def test_no_julia_is_none(self):
        self.assertIsNone(toolkit.julia_version("/nonexistent/julia"))
        self.assertFalse(toolkit.have_reference_julia("/nonexistent/julia"))

    def test_first_difference(self):
        self.assertIsNone(toolkit.first_difference([1, 2], [1, 2]))
        self.assertEqual(toolkit.first_difference([1, 2, 3], [1, 5, 3]), (1, 2, 5))
        self.assertEqual(toolkit.first_difference([1], [1, 4]), (1, None, 4))
        self.assertEqual(toolkit.first_difference("ab", "a"), (1, "b", None))


if __name__ == "__main__":
    unittest.main()
