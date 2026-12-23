#!/usr/bin/env python3
"""Moves crates into a group's directory, and every reference with them (#778).

    tools/python/move_crates.py GROUP NAME...     git mv crates/NAME to crates/GROUP/NAME, and rewrite

For each crate: `git mv` its directory; rewrite every path and Bazel label naming it (`crates/NAME`,
`//crates/NAME`) in the repository's tracked text files; and recompute every relative Markdown link
whose file or target moved, from where each is before the move to where it is after. The tools
themselves find crates through `crate_dirs.py`, so they need no rewriting. AnTT module names come
from the Bazel target, not the directory, so no proof changes.
"""

import os
import pathlib
import re
import subprocess
import sys

from crate_size import ROOT

TEXT = {".md", ".rt", ".antt", ".py", ".sh", ".jl", ".bazel", ".bzl", ".txt", ".json", ".toml", ".yml", ".yaml", ".bazelrc"}
LINK = re.compile(r"(\]\()([^)\s#]+)((?:#[^)\s]*)?\))")


def moved(path, moves):
    """Where a repository path (relative, POSIX) is after the moves."""
    p = pathlib.PurePosixPath(path)
    for old, new in moves.items():
        if p == old or old in p.parents:
            return new / p.relative_to(old)
    return p


def relink(text, old_file, moves):
    """`text`, a Markdown file that was at `old_file`, its relative links rewritten for the moves."""
    new_file = moved(old_file, moves)

    def fix(m):
        target = m.group(2)
        if re.match(r"^[a-z]+:|^/", target):
            return m.group(0)
        old_target = pathlib.PurePosixPath(os.path.normpath(os.path.join(str(old_file.parent), target)))
        if old_target.parts and old_target.parts[0] == "..":
            return m.group(0)
        new_target = moved(old_target, moves)
        if new_file == old_file and new_target == old_target:
            return m.group(0)
        rel = os.path.relpath(str(new_target), str(new_file.parent))
        if target.endswith("/") and not rel.endswith("/"):
            rel += "/"
        return m.group(1) + rel + m.group(3)

    return LINK.sub(fix, text)


def rename(text, names, group):
    """`text` with each `crates/NAME` path or label of the named crates under `crates/GROUP/`."""
    # A path or label at a word's start, or under `bazel-bin/`; not inside another path (`tests/crates/x`).
    pattern = re.compile(r"(?:(?<=bazel-bin/)|(?<![\w/.-]))(//)?crates/(%s)(?=[/:\"'`\s)\],.;]|$)" % "|".join(sorted(names)))
    return pattern.sub(lambda m: f"{m.group(1) or ''}crates/{group}/{m.group(2)}", text)


def main(argv):
    if len(argv) < 2:
        print(__doc__.strip().splitlines()[2], file=sys.stderr)
        return 2
    group, names = argv[0], argv[1:]
    moves = {pathlib.PurePosixPath(f"crates/{n}"): pathlib.PurePosixPath(f"crates/{group}/{n}") for n in names}
    for old in moves:
        if not (ROOT / old).is_dir():
            sys.exit(f"error: {old} isn't a directory")
    files = subprocess.run(["git", "ls-files"], cwd=ROOT, capture_output=True, text=True, check=True).stdout.split()
    texts = {}
    for f in files:
        p = pathlib.PurePosixPath(f)
        # The tools' tests hold sample layouts as data: a move mustn't rewrite them.
        if p.parent == pathlib.PurePosixPath("tools/python") and p.name.endswith("_test.py"):
            continue
        if p.suffix in TEXT or p.name in ("BUILD.bazel", "MODULE.bazel", ".bazelignore"):
            try:
                texts[p] = (ROOT / p).read_text()
            except (UnicodeDecodeError, FileNotFoundError):
                pass
    (ROOT / "crates" / group).mkdir(exist_ok=True)
    for old, new in moves.items():
        subprocess.run(["git", "mv", str(old), str(new)], cwd=ROOT, check=True)
    changed = 0
    for old_path, text in texts.items():
        new_text = rename(text, names, group)
        if old_path.suffix == ".md":
            new_text = relink(new_text, old_path, moves)
        if new_text != text:
            (ROOT / moved(old_path, moves)).write_text(new_text)
            changed += 1
    print(f"moved {len(moves)} crates into crates/{group}/; rewrote {changed} files")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
