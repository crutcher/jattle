"""Where each crate is (#778): a crate's name to its directory, wherever under `crates/` it sits.

The module for the Python tools. Its command line, for shell and Julia, is
`tools/typescript/src/crate_dirs.ts` (`NAME`, or `--all`), over `tools/typescript/lib/crate_dirs.ts`, the
same in TypeScript; this copy stays, as #829 decided, until its last Python importer is ported.

A top-level crate is a package under `crates/` with a `rattle_library` or `rattle_binary` and a `src/`
(`crates()`, as `tools/typescript/lib/crate_size.ts` finds them) that isn't inside another crate's package: `crates/math/nat`. Its name is its
directory's last part, which is also its target's. Tools find crates through this module, never by
writing `crates/NAME`, so that moving a crate between groups needs no tool to change
(`crate_dirs_test.py` checks the tools for such paths).
"""

import functools
import pathlib
import re
import subprocess

from toolkit import ROOT


def crates():
    """Each package with a rattle_library or rattle_binary and a src/: (package, target name), in
    `git ls-files` order: `tools/typescript/lib/crate_size.ts`'s `crates`, kept here for the Python tools (#1783)."""
    found = []
    tracked = subprocess.run(["git", "ls-files", "*BUILD.bazel"], cwd=ROOT, capture_output=True, text=True).stdout.split()
    for build in tracked:
        package = pathlib.Path(build).parent
        if not (ROOT / package / "src").is_dir():
            continue
        rule = re.search(r"rattle_(library|binary)\(\s*name\s*=\s*\"([^\"]+)\"", (ROOT / build).read_text())
        if rule:
            found.append((package, rule.group(2)))
    return found


def top_level(packages):
    """The top-level crates among `packages` (paths relative to the root): name → directory."""
    pk = {pathlib.PurePosixPath(p) for p in packages}
    out = {}
    for p in sorted(pk):
        if not p.parts or p.parts[0] != "crates":
            continue
        if any(a in pk for a in p.parents):
            continue
        if p.name in out:
            raise ValueError(f"two crates named {p.name}: {out[p.name]} and {p}")
        out[p.name] = p
    return out


@functools.lru_cache(maxsize=None)
def crate_dirs():
    """Every top-level crate of the repository: name → directory, relative to the root."""
    return top_level(p for p, _ in crates())


def crate_path(name):
    """Crate NAME's directory relative to the root, as text: `crates/math/nat` (or `crates/math/nat`)."""
    dirs = crate_dirs()
    if name not in dirs:
        raise KeyError(f"no crate named {name}")
    return str(dirs[name])


def crate_dir(name):
    """Crate NAME's directory, as an absolute path."""
    return ROOT / crate_path(name)


def label(name, target=None):
    """A Bazel label in crate NAME's package: `//crates/math/nat:nat`, or `//crates/math/nat:TARGET`."""
    return f"//{crate_path(name)}:{target or name}"

