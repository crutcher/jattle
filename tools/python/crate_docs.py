#!/usr/bin/env python3
"""Checks that each crate's README meets docs/CRATES.md's baseline (#234).

    tools/python/crate_docs.py           each crate, its kind, and what its README lacks; exits 1 if any lacks one

What is checked is what can be read off the README: that it exists, its title names the crate, and
it has the sections that the crate's kind requires; and that a top-level library crate has a proof
ledger, `PROOFS.md` (#369), which `tools/python/proof_ledger.py` checks. Whether they say anything true is review's job.
"""

import re
import sys

from crate_size import ROOT, crates


def kind_of(package, target):
    """`library`, `test package` or `binary`, as docs/CRATES.md defines them."""
    build = (ROOT / package / "BUILD.bazel").read_text()
    if re.search(r'rattle_binary\(\s*name\s*=\s*"' + re.escape(target) + '"', build) or target.endswith("_unproved"):
        return "binary"
    if package.name in ("tests", "laws") or str(package).startswith("tests/conformance"):
        return "test package"
    return "library"


REQUIRED = {
    "library": [r"\*\*Use it when:?\*\*", r"\*\*Not for:?\*\*", r"^## How it is (checked|tested)", r"^## Pitfalls"],
    "test package": [r"^## What it checks", r"^## Running it", r"^## How it is (checked|tested)"],
    "binary": [r"^## Running it", r"^## How it is (checked|tested)"],
}

LABELS = {
    r"\*\*Use it when:?\*\*": "**Use it when**", r"\*\*Not for:?\*\*": "**Not for**",
    r"^## How it is (checked|tested)": "## How it is checked", r"^## Pitfalls": "## Pitfalls",
    r"^## What it checks": "## What it checks", r"^## Running it": "## Running it",
}


def problems(package, target):
    readme = ROOT / package / "README.md"
    if not readme.exists():
        return ["no README.md"]
    text = readme.read_text()
    found = []
    title = text.split("\n", 1)[0]
    if not re.match(r"^# " + re.escape(target) + r": \S", title):
        found.append(f"the title isn't `# {target}: what it is`")
    for pattern in REQUIRED[kind_of(package, target)]:
        if not re.search(pattern, text, re.M):
            found.append(f"no {LABELS[pattern]}")
    if kind_of(package, target) == "library" and len(package.parts) == 2 and not (ROOT / package / "PROOFS.md").exists():
        found.append("no PROOFS.md (the crate's proof ledger, #369)")
    if target.endswith("_unproved") and "unproved" not in text.split("\n## ", 1)[0].lower():
        found.append("an _unproved crate's summary doesn't say why it is unproved")
    return found


def main():
    bad = 0
    for package, target in sorted(crates()):
        found = problems(package, target)
        status = "ok" if not found else "; ".join(found)
        print(f"{str(package):<34} {kind_of(package, target):<13} {status}")
        bad += bool(found)
    if bad:
        print(f"{bad} crate(s) don't meet docs/CRATES.md's baseline", file=sys.stderr)
    return 1 if bad else 0


if __name__ == "__main__":
    sys.exit(main())
