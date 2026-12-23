#!/usr/bin/env python3
"""Checks that each crate's README meets docs/CRATES.md's baseline (#234).

    tools/python/crate_docs.py           each crate, its kind, and what its README lacks; exits 1 if any lacks one

What is checked is what can be read off the README: that it exists, its title names the crate, and
it has the sections that the crate's kind requires; and that a top-level library crate has a proof
ledger, `PROOFS.md` (#369), which `tools/python/proof_ledger.py` checks. Whether they say anything true is review's job.

And every container level of `crates/` (#770): `crates/` itself and any directory between it and a crate
that isn't a crate, such as a group's, has a README.md that links each crate or container directly
inside it, as `[name](name)` or `[name](name/)`, so that the index can't fall behind; and a group's
README links every library under it (`[nat_testing](nat/testing)`), the row docs/CRATES.md's
**Listed** asks for.
"""

import pathlib
import re
import sys

import crate_dirs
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


# Marks a library doesn't have yet, each with its issue: totality needs loop measures there (#950).
PENDING_MARKS = {
    "check": ("#![total]",),
    "corpus": ("#![total]",),
    "nat_testing": ("#![total]",),
}

MARKS = ("#![total]", "#![never_panics]")


def mark_problems(target, root_text):
    """The marks a library's root lacks (docs/CRATES.md, Marks): `root_text` is its src/lib.rt."""
    def has(mark):  # `#![total(derives)]` counts as `#![total]`
        return re.search(re.escape(mark[:-1]) + r"(\(|\])", root_text) is not None
    return [f"its root has no `{mark}` (docs/CRATES.md, Marks; #950)"
            for mark in MARKS if not has(mark) and mark not in PENDING_MARKS.get(target, ())]


def is_top_level(package):
    """Whether a package is a top-level crate's (`crate_dirs`), wherever its group puts it (#778)."""
    return pathlib.PurePosixPath(package) in set(crate_dirs.crate_dirs().values())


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
    if kind_of(package, target) == "library" and is_top_level(package) and not (ROOT / package / "PROOFS.md").exists():
        found.append("no PROOFS.md (the crate's proof ledger, #369)")
    if target.endswith("_unproved") and "unproved" not in text.split("\n## ", 1)[0].lower():
        found.append("an _unproved crate's summary doesn't say why it is unproved")
    return found


def containers(packages):
    """The container directories of `crates/` (#770), each with the names directly inside it that hold
    crates: `crates` itself, and each directory between it and a crate that isn't a package itself."""
    pk = {pathlib.PurePath(p) for p in packages}
    top = pathlib.PurePath("crates")
    out = {}
    for p in pk:
        if not p.parts or p.parts[0] != "crates" or p == top:
            continue
        child, parent = p, p.parent
        while parent not in pk:
            out.setdefault(parent, set()).add(child.name)
            if parent == top or not parent.parts:
                break
            child, parent = parent, parent.parent
    return out


def container_problems(text, children):
    """What a container's README lacks: the file, or a link to each child."""
    if text is None:
        return ["no README.md"]
    return [f"doesn't link {c}" for c in sorted(children) if f"]({c})" not in text and f"]({c}/)" not in text]


def unlisted(libraries, readme_texts):
    """The libraries a group's README doesn't link (#778): each library package under
    `crates/GROUP/` needs `](PATH)` or `](PATH/)` in that group's README, PATH relative to the group."""
    out = []
    for package in sorted(pathlib.PurePosixPath(p) for p in libraries):
        parts = package.parts
        if len(parts) < 3 or parts[0] != "crates":
            continue
        group, rel = parts[1], "/".join(parts[2:])
        text = readme_texts.get(group)
        if text is not None and f"]({rel})" not in text and f"]({rel}/)" not in text:
            out.append(f"{pathlib.PurePosixPath(*parts[:2])}/README.md doesn't list {package}")
    return out


def main():
    bad = 0
    libraries = [p for p, t in crates() if kind_of(p, t) == "library"]
    texts = {}
    for package in libraries:
        parts = pathlib.PurePosixPath(package).parts
        if len(parts) >= 3:
            readme = ROOT / pathlib.PurePosixPath(*parts[:2]) / "README.md"
            if readme.exists():
                texts[parts[1]] = readme.read_text()
    for problem in unlisted(libraries, texts):
        print(f"{problem:<48} index")
        bad += 1
    for container, children in sorted(containers(p for p, _ in crates()).items()):
        readme = ROOT / container / "README.md"
        found = container_problems(readme.read_text() if readme.exists() else None, children)
        status = "ok" if not found else "; ".join(found)
        print(f"{str(container) + '/':<34} {'container':<13} {status}")
        bad += bool(found)
    for package, target in sorted(crates()):
        found = problems(package, target)
        if kind_of(package, target) == "library":
            roots = [ROOT / package / "src" / n for n in ("lib.rt", "main.rt")]
            root = next((r for r in roots if r.exists()), None)
            if root:
                found += mark_problems(target, root.read_text())
        status = "ok" if not found else "; ".join(found)
        print(f"{str(package):<34} {kind_of(package, target):<13} {status}")
        bad += bool(found)
    if bad:
        print(f"{bad} crate(s) don't meet docs/CRATES.md's baseline", file=sys.stderr)
    return 1 if bad else 0


if __name__ == "__main__":
    sys.exit(main())
