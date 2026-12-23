#!/usr/bin/env python3
"""Finds lemmas by name or by the shape of what they state, across AnTT's libraries, Rattle's libraries
and Verne's crates. Run it before proving a general lemma: the one you need may exist already.

    tools/python/lemmas.py drop ∷                     statements that mention both `drop` and `∷`
    tools/python/lemmas.py drop drop                  `drop` at least twice, as `drop m (drop n l)` has it
    tools/python/lemmas.py 'reverse (' ++             reverse of an append
    tools/python/lemmas.py --name take                lemmas whose name has `take`
    tools/python/lemmas.py --rulesets                 the named rule sets, with what each holds
    tools/python/lemmas.py drop --limit 5

Each hit prints the module to import from (`from MODULE use NAME`) and the full statement. A word in
the query matches a whole symbol of the statement (`drop` doesn't match `drop_next`'s name unless
`--name`); hits that mention every word come first, ranked by how much of the statement the query
covers, so a short, exact statement beats a long one that happens to mention the words. Lemmas from
AnTT's and Rattle's libraries rank first, then a Verne crate's exported ones, then a crate's own
proofs: the widest is the one to import, and a narrower copy is a sign of a lemma proved twice.

Where it looks:
- AnTT's `native` (antt/lib/native/src) and `std` (antt/lib/src) libraries;
- Rattle's libraries' specs (`Rattle.<crate>.specs.*`), lemmas under `specs/Lemmas` included;
- Rattle's logic libraries (`RattleIntegers`, `RattleIeee`, `RattleSep`, ...), each named by its
  `antt-project.json`;
- Verne's crates: `specs/` and `lemmas/` (importable from other crates) and `proofs/` (only from the
  crate itself), marked as such.
Rattle's own `proofs/` directories aren't listed, since no other crate can import them.
"""

import argparse
import collections
import json
import os
import pathlib
import re
import sys

from toolkit import ROOT
from crate_dirs import crate_dir, crate_dirs, crate_path, label
RATTLE = pathlib.Path(os.environ.get("RATTLE", ROOT.parent / "rattle"))

DECL = re.compile(r"^\s*(?:abbrev |unfoldable )?pub ([^\s:]+) :(.*)$")
RULESET = re.compile(r"^\s*pub ruleset ([^\s=]+)\s*=\s*\((.*)$")
RECORD = re.compile(r"^\s*(?:pub )?record \S+ .*\bwhere\s*$")
TOKEN = re.compile(r"[\w?'-]+|[^\s\w()]+")


def sources():
    """(module prefix, root directory, note) for each library searched."""
    out = [
        ("native", RATTLE / "antt/lib/native/src", ""),
        ("std", RATTLE / "antt/lib/src", ""),
    ]
    for crate in sorted((RATTLE / "rattle/library").glob("*/specs")):
        out.append((f"Rattle.{crate.parent.name}.specs", crate, ""))
    # Rattle's logic libraries (RattleIntegers, RattleIeee, RattleSep, ...), each named by its antt-project.json.
    for project in sorted((RATTLE / "rattle/logic").rglob("antt-project.json")):
        if "/tests/" in str(project):
            continue
        try:
            name = json.loads(project.read_text()).get("name")
        except (OSError, ValueError):
            continue
        if name and (project.parent / "src").is_dir():
            out.append((name, project.parent / "src", ""))
    for crate in (CRATES[n] for n in sorted(CRATES)):
        if (crate / "specs").is_dir():
            out.append((f"Rattle.{crate.name}.specs", crate / "specs", ""))
        if (crate / "lemmas").is_dir():
            out.append((f"Rattle.{crate.name}.specs.Lemmas", crate / "lemmas", ""))
        if (crate / "proofs").is_dir():
            out.append((f"Rattle.{crate.name}.crate.proofs", crate / "proofs", f"only within {crate.name}"))
    return out


def module_of(prefix, root, path):
    rel = path.relative_to(root).with_suffix("")
    parts = [p for p in rel.parts if p != "Lib"]
    return ".".join([prefix] + parts)


def declarations():
    """Yields (kind, name, statement, module, note, file:line) for each public lemma and rule set."""
    for prefix, root, note in sources():
        if not root.is_dir():
            continue
        for path in sorted(root.rglob("*.antt")):
            module = module_of(prefix, root, path)
            lines = path.read_text(errors="replace").splitlines()
            i = 0
            record_indent = None
            while i < len(lines):
                line = lines[i]
                indent = len(line) - len(line.lstrip())
                # A record's `pub` fields aren't lemmas to import: skip the record's indented body.
                if record_indent is not None:
                    if line.strip() and indent <= record_indent:
                        record_indent = None
                    else:
                        i += 1
                        continue
                if RECORD.match(line):
                    record_indent = indent
                    i += 1
                    continue
                m = DECL.match(line)
                r = RULESET.match(line)
                if m or r:
                    name = (m or r).group(1)
                    text = (m or r).group(2).strip()
                    start = i
                    # The statement goes on over indented lines, until the definition or a blank line.
                    while i + 1 < len(lines) and lines[i + 1].startswith((" ", "\t")) and lines[i + 1].strip() \
                            and not lines[i + 1].lstrip().startswith(("--", "unfolding")) \
                            and not DECL.match(lines[i + 1]) and not RULESET.match(lines[i + 1]):
                        if m and re.match(rf"\s*{re.escape(name)}\b", lines[i + 1]):
                            break
                        i += 1
                        text += " " + lines[i].strip()
                    if r:
                        text = text.rstrip(")").strip()
                    yield ("ruleset" if r else "lemma", name, " ".join(text.split()), module, note,
                           f"{path}:{start + 1}")
                i += 1


# Verne's crates, name → directory, wherever their groups put them (#778).
CRATES = {n: crate_dir(n) for n in crate_dirs()}
VERNE_CRATES = set(CRATES)


def reach(module, note):
    """How widely a lemma can be used: 2 for AnTT's and Rattle's libraries, 1 for a Verne crate's
    exported specs and lemmas, 0 for a crate's own proofs. A search prefers the widest, which is the one
    to import rather than copy."""
    if note:
        return 0
    parts = module.split(".")
    if parts[0] == "Rattle" and len(parts) > 1 and parts[1] in VERNE_CRATES:
        return 1
    return 2


def score(query, name, statement, by_name):
    """How well a declaration fits the query: None if it doesn't mention every word, as many times as
    the query does (`drop drop` asks for two `drop`s, the shape of `drop m (drop n l)`, #515)."""
    if by_name:
        return 1.0 if all(q in name for q in query) else None
    counts = collections.Counter(TOKEN.findall(statement) + [name])
    # A name's pieces count too, but not on top of the statement's: `div mul le` finds `div-mul-le_self`,
    # whose statement has `/` and `*`, while `drop drop` still asks the statement for two.
    pieces = collections.Counter(w for w in re.split(r"[-_]", name) if w and w != name)
    wanted = collections.Counter(query)
    for q, n in wanted.items():
        if max(counts[q] or statement.count(q), pieces[q]) < n:
            return None
    exact = sum(min(counts[q], n) for q, n in wanted.items())
    return exact + len(query) / (1 + len(statement) / 40)


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("query", nargs="*", help="words or symbols that the statement must mention")
    ap.add_argument("--name", action="store_true", help="match the words against lemma names instead")
    ap.add_argument("--rulesets", action="store_true", help="list rule sets (filtered by the query, if any)")
    ap.add_argument("--limit", type=int, default=15)
    args = ap.parse_args()
    if not args.query and not args.rulesets:
        ap.error("give a query, or --rulesets")

    hits = []
    for kind, name, statement, module, note, where in declarations():
        if args.rulesets != (kind == "ruleset"):
            continue
        s = score(args.query, name, statement, args.name) if args.query else 1.0
        if s is not None:
            hits.append((s + reach(module, note), kind, name, statement, module, note, where))
    hits.sort(key=lambda h: (-h[0], len(h[3])))
    for s, kind, name, statement, module, note, where in hits[:args.limit]:
        tag = f"  ({note})" if note else ""
        print(f"from {module} use {name}{tag}")
        print(f"    {name} {'=' if kind == 'ruleset' else ':'} {statement}")
    shown = min(len(hits), args.limit)
    print(f"{shown} of {len(hits)} match{'' if len(hits) == 1 else 'es'}" + (" (more with --limit)" if len(hits) > shown else ""))
    return 0 if hits else 1


if __name__ == "__main__":
    sys.exit(main())
