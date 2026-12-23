#!/usr/bin/env python3
"""Where each crate is (#778): a crate's name to its directory, wherever under `crates/` it sits.

    tools/python/crate_dirs.py NAME      the directory of crate NAME, relative to the repository's root
    tools/python/crate_dirs.py --all     every top-level crate: its name, then its directory

A top-level crate is a package under `crates/` with a `rattle_library` or `rattle_binary` and a `src/`
(`crate_size.crates`) that isn't inside another crate's package: `crates/math/nat`, or after the grouping
of #778 `crates/math/nat`. Its name is its directory's last part, which is also its target's. Tools
find crates through this module, never by writing `crates/NAME`, so that moving a crate between
groups needs no tool to change (`crate_dirs_test.py` checks the tools for such paths).
"""

import functools
import pathlib
import sys

from crate_size import ROOT, crates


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


def main(argv):
    if argv == ["--all"]:
        for name, path in sorted(crate_dirs().items()):
            print(f"{name} {path}")
        return 0
    if len(argv) != 1:
        print(__doc__.strip().splitlines()[2], file=sys.stderr)
        return 2
    try:
        print(crate_path(argv[0]))
    except KeyError as e:
        print(f"error: {e.args[0]}", file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
