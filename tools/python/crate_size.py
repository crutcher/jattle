"""The Rattle crates, and the lines a reproof of each reads (#143): the library half of
`tools/typescript/src/crate_size.ts`, which is the tool (#829).

This copy stays, as #829 decided, until its last Python importer (`crate_dirs`, `crate_docs`,
`group_check`, `move_crates`) is ported; `tools/typescript/lib/crate_size.ts` is the same in TypeScript.
Lines are those of a crate's `src/` (`.rt`), `specs/`, `proofs/` and `lemmas/` (`.antt`).
"""

import pathlib
import re
import subprocess

from toolkit import ROOT

PARTS = {"src": ".rt", "specs": ".antt", "proofs": ".antt", "lemmas": ".antt"}


def crates():
    """Each package with a rattle_library or rattle_binary and a src/: (package, target name)."""
    found = []
    tracked = subprocess.run(["git", "ls-files", "*BUILD.bazel"], cwd=ROOT, capture_output=True, text=True).stdout.split()
    for build in tracked:
        text = (ROOT / build).read_text()
        package = pathlib.Path(build).parent
        if not (ROOT / package / "src").is_dir():
            continue
        for rule in re.finditer(r"rattle_(library|binary)\(\s*name\s*=\s*\"([^\"]+)\"", text):
            found.append((package, rule.group(2)))
            break
    return found


def lines(package):
    """The lines of a crate's code, specs, proofs and lemmas: what an edit's reproof reads."""
    total = 0
    for part, suffix in PARTS.items():
        for path in (ROOT / package / part).rglob(f"*{suffix}"):
            total += len(path.read_text().splitlines())
    return total
