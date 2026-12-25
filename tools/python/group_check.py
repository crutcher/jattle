#!/usr/bin/env python3
"""Checks the crate groups' two rules (#770, #778).

    tools/python/group_check.py          each rule's breaks; exits 1 if any isn't an exception

- **Order:** a crate depends only on crates of its own group or of a group before it, in the order
  rattle, math, util, verne.
- **Generic:** a crate of `rattle` or `math` holds no Julia or Verne specifics. What can be read off
  the files is checked: no `.rt`, `.antt`, `.md`, `.py` or `BUILD.bazel` file of the crate mentions
  Julia or Verne.

A crate's group is the directory it sits in, `crates/GROUP/NAME`; while a crate is still at
`crates/NAME`, its section of `crates/README.md` (`## GROUP`, then a link to it). The breaks known
today are listed in `group_check_exceptions.txt`, each with the layer of #778 that removes it; a
break that isn't listed fails, and so does a listed one that no longer breaks, so the list only
shrinks.
"""

import pathlib
import re
import sys

from crate_dirs import crate_dirs
from crate_size import ROOT

GROUPS = ["rattle", "math", "util", "verne"]
GENERIC = {"rattle", "math"}
EXCEPTIONS = ROOT / "tools/typescript/src/group_check_exceptions.txt"  # moved beside the port (#1712)
WORD = re.compile(r"\b(Julia|Verne|verne)\b")
SUFFIXES = {".rt", ".antt", ".md", ".py"}


def readme_groups(text):
    """Group by crate name, from `crates/README.md`'s sections."""
    out, group = {}, None
    for line in text.splitlines():
        m = re.match(r"^## (\w+)\s*$", line)
        if m:
            group = m.group(1) if m.group(1) in GROUPS else None
            continue
        if group:
            for name in re.findall(r"\[(\w+)\]\(\1/?\)", line):
                out[name] = group
    return out


def groups(dirs, readme_text):
    """Each crate's group: its directory's, or the README's while it is still flat."""
    listed = readme_groups(readme_text)
    out = {}
    for name, path in dirs.items():
        parts = pathlib.PurePosixPath(path).parts
        if len(parts) == 3 and parts[1] in GROUPS:
            out[name] = parts[1]
        elif name in listed:
            out[name] = listed[name]
    return out


def owner(package, dirs):
    """The top-level crate a package belongs to, if any."""
    p = pathlib.PurePosixPath(package)
    for name, path in dirs.items():
        if p == path or path in p.parents:
            return name
    return None


def dependencies(dirs):
    """Each crate's dependencies on other crates, from its packages' BUILD.bazel files."""
    out = {name: set() for name in dirs}
    for name, path in dirs.items():
        for build in (ROOT / path).rglob("BUILD.bazel"):
            for label in re.findall(r'"//(crates/[\w/]+)(?::[\w.-]+)?"', build.read_text()):
                dep = owner(label, dirs)
                if dep and dep != name:
                    out[name].add(dep)
    return out


def order_breaks(deps, group_of):
    rank = {g: i for i, g in enumerate(GROUPS)}
    return sorted((a, b) for a, bs in deps.items() for b in bs
                  if a in group_of and b in group_of and rank[group_of[b]] > rank[group_of[a]])


def mentions(dirs, group_of):
    """Each generic crate's files that mention Julia or Verne: (crate, path within it)."""
    out = []
    for name, path in sorted(dirs.items()):
        if group_of.get(name) not in GENERIC:
            continue
        for f in sorted((ROOT / path).rglob("*")):
            if f.is_file() and (f.suffix in SUFFIXES or f.name == "BUILD.bazel") and WORD.search(f.read_text(errors="replace")):
                out.append((name, str(f.relative_to(ROOT / path))))
    return out


def exceptions(text):
    """The listed breaks: `dep A B` and `generic CRATE PATH` lines, each with a reason after `#`."""
    deps, generic = set(), set()
    for line in text.splitlines():
        body = line.split("#", 1)[0].split()
        if not body:
            continue
        if body[0] == "dep" and len(body) == 3:
            deps.add((body[1], body[2]))
        elif body[0] == "generic" and len(body) == 3:
            generic.add((body[1], body[2]))
        else:
            raise ValueError(f"group_check_exceptions.txt: can't read {line!r}")
    return deps, generic


def problems(dirs, readme_text, deps, found_mentions, listed):
    group_of = groups(dirs, readme_text)
    out = [f"{name}: no group (crates/README.md lists it under none)" for name in sorted(dirs) if name not in group_of]
    allowed_deps, allowed_generic = listed
    breaks = set(order_breaks(deps, group_of))
    out += [f"{a} ({group_of[a]}) depends on {b} ({group_of[b]}), a later group" for a, b in sorted(breaks - allowed_deps)]
    out += [f"exception `dep {a} {b}` no longer breaks the order: remove it" for a, b in sorted(allowed_deps - breaks)]
    found = set(found_mentions)
    out += [f"{c}/{p}: a {group_of[c]} crate's file mentions Julia or Verne" for c, p in sorted(found - allowed_generic)]
    out += [f"exception `generic {c} {p}` no longer mentions Julia or Verne: remove it" for c, p in sorted(allowed_generic - found)]
    return out


def main():
    dirs = crate_dirs()
    readme = (ROOT / "crates/README.md").read_text()
    group_of = groups(dirs, readme)
    found = problems(dirs, readme, dependencies(dirs), mentions(dirs, group_of), exceptions(EXCEPTIONS.read_text()))
    for p in found:
        print(p)
    listed = exceptions(EXCEPTIONS.read_text())
    print(f"{len(dirs)} crates in {len(set(group_of.values()))} groups; {len(listed[0])} order and {len(listed[1])} generic exceptions left (#778)")
    return 1 if found else 0


if __name__ == "__main__":
    sys.exit(main())
