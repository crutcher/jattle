#!/usr/bin/env python3
"""Proof ledgers (#369): what each crate claims, how each claim stands, and what it rests on.

    tools/python/proof_ledger.py              check every ledger, and print the stack's status
    tools/python/proof_ledger.py --claim ID   one claim, and everything it rests on
    tools/python/proof_ledger.py --missing    the contracts no ledger row cites: each crate's public Rattle
                                       functions with an `ensures` (not tests, not drivers)
    tools/python/proof_ledger.py --missing --since REF
                                       only those added since the git revision REF (presubmit warns of
                                       these for `origin/main`: a new public contract wants a row, or a
                                       reason it needs none)

A ledger is `crates/GROUP/NAME/PROOFS.md`, or `docs/PROOFS.md` for the stack. Its claims are the rows of
a table with the columns `Id | Claim | Status | Rests on`:

| Id | Claim | Status | Rests on |
|---|---|---|---|
| `normalize.nfc` | `nfc` is `specs.nfc` | proved: `nfc` | `normalize.compose`, `normalize.nfd` |

The status is one of:
- `proved: `NAME``: a Rattle function with an `ensures` clause in the crate's `src/`, or a public
  theorem in its `.antt` files;
- `proved: `NAME`, assuming: TEXT`: the same, under assumptions given in words;
- `checked: `NAME` …`: a test function (`fn NAME`) in the crate or `tests/`, `difftest CRATE OP`, an
  operation of `tools/python/difftest.py`, a script under `tools/` that presubmit runs, or the path of a
  script that an `sh_test` beside it runs;
- `proved: `marks``: the crate's root is `#![total]` and `#![never_panics]`, so the build proves that
  every function ends and never panics, but those that state an exemption (ADR 0004);
- `composed`: only in `docs/PROOFS.md`, a claim that is its parts;
- `open: #N`: not yet shown, with its issue.

A claim's own status is the weakest it can be: `proved`, then `assuming`, then `checked`, then
`open`. Its transitive status is the weakest over it and everything it rests on, so a claim is fully
proved only when everything under it is.
"""
import argparse
import pathlib
import re
import subprocess
import sys

from toolkit import ROOT
from crate_dirs import crate_dirs

# The order of strength, strongest first.
LEVELS = ["proved", "assuming", "checked", "open"]

ID = re.compile(r"^[a-z][a-z0-9_]*(\.[a-z0-9_-]+)+$")


class Claim:
    def __init__(self, cid, text, status, level, name, rests, where):
        self.id = cid
        self.text = text
        self.status = status
        self.level = level
        self.name = name
        self.rests = rests
        self.where = where


def ticked(cell):
    """The backticked names in a cell, in order."""
    return re.findall(r"`([^`]+)`", cell)


def parse_status(cell):
    """A status cell's level and the name it cites, or an error."""
    s = cell.strip()
    if s == "composed":
        return "composed", None, None
    m = re.match(r"^proved: `([^`]+)`(, assuming: .+)?$", s)
    if m:
        return ("assuming" if m.group(2) else "proved"), m.group(1), None
    m = re.match(r"^checked: `([^`]+)`", s)
    if m:
        return "checked", m.group(1), None
    m = re.match(r"^open: #(\d+)", s)
    if m:
        return "open", None, None
    return None, None, f"a status is `proved: `NAME``, `checked: `NAME``, `composed` or `open: #N`, not `{s}`"


def parse_ledger(path, text):
    """The claims of a ledger's table, and the errors found."""
    claims, errors = [], []
    rows = [l for l in text.splitlines() if l.startswith("|")]
    if len(rows) < 2:
        return claims, [f"{path}: no table of claims"]
    head = [c.strip() for c in rows[0].strip("|").split("|")]
    if head != ["Id", "Claim", "Status", "Rests on"]:
        return claims, [f"{path}: the table's columns are `Id | Claim | Status | Rests on`, not {head}"]
    for n, row in enumerate(rows[2:], 3):
        cells = [c.strip() for c in row.strip().strip("|").split("|")]
        where = f"{path}, row {n - 2}"
        if len(cells) != 4:
            errors.append(f"{where}: {len(cells)} cells, not 4")
            continue
        ids = ticked(cells[0])
        if len(ids) != 1 or not ID.match(ids[0]):
            errors.append(f"{where}: an id is one backticked `crate.name`, not `{cells[0]}`")
            continue
        level, name, err = parse_status(cells[2])
        if err:
            errors.append(f"{where}: {err}")
            continue
        claims.append(Claim(ids[0], cells[1], cells[2], level, name, ticked(cells[3]), where))
    return claims, errors


# Each crate's directory relative to ROOT, by name (#778): `crate_dirs`', unless a test gives its own.
CRATES = None


def crate_rel(crate):
    return (CRATES if CRATES is not None else {n: str(p) for n, p in crate_dirs().items()})[crate]


def crate_base(crate):
    return ROOT / crate_rel(crate)


def crate_files(crate, suffixes):
    base = crate_base(crate)
    return [p for p in base.rglob("*") if p.suffix in suffixes and p.is_file()]


def theorem_exists(crate, name):
    """Whether `name` is a function with an `ensures` in the crate's code, or a public theorem in its
    AnTT files."""
    if name == "marks":
        roots = [crate_base(crate) / "src" / n for n in ("lib.rt", "main.rt")]
        root = next((r for r in roots if r.exists()), None)
        text = root.read_text(errors="replace") if root else ""
        return re.search(r"#!\[total(\(|\])", text) is not None and "#![never_panics]" in text
    last = name.split("::")[-1]
    # A function with clauses has its body's `{` on a line of its own (indented, for a method), and its
    # clauses hold braces of
    # their own. The signature is what comes before, cut at the next `fn`, so that a function with no
    # clauses can't borrow the next one's.
    fn = re.compile(r"\bfn " + re.escape(last) + r"\b(.*?)\n[ \t]*\{[ \t]*\n", re.S)
    # A trait's method states its contract on a declaration with no body, ended by `;`.
    decl = re.compile(r"\bfn " + re.escape(last) + r"\b")
    for p in crate_files(crate, {".rt"}):
        text = p.read_text(errors="replace")
        for m in fn.finditer(text):
            signature = re.split(r"\bfn ", m.group(1), maxsplit=1)[0]
            if re.search(r"\bensures\b", signature):
                return True
        for m in decl.finditer(text):
            lines = text[m.start():].split("\n")
            for i, line in enumerate(lines[:40]):
                if line.strip() == "{" or (i > 0 and re.match(r"\s*(pub )?fn ", line)):
                    break
                if line.rstrip().endswith(";"):
                    if re.search(r"\bensures\b", "\n".join(lines[:i + 1])):
                        return True
                    break
    thm = re.compile(r"^\s*(abbrev |unfoldable )?pub " + re.escape(name) + r"(\s|$|\{)", re.M)
    for p in crate_files(crate, {".antt"}):
        # What a reject fixture states is refused, so it proves nothing (law_fixtures.py).
        if p.parent.name == "reject" and p.parent.parent.name == "laws":
            continue
        if thm.search(p.read_text(errors="replace")):
            return True
    return False


def check_exists(crate, name):
    """Whether a check named in a `checked` row exists: a test function in the crate or `tests/`, a
    difftest operation, or a script that is run: one of `tools/`, or an `sh_test`'s."""
    if name.startswith("tools/"):
        return (ROOT / name).is_file()
    if name.endswith(".sh"):
        script = ROOT / name
        build = script.parent / "BUILD.bazel"
        rules = re.findall(r"^sh_test\((.*?)^\)", build.read_text(), re.S | re.M) if build.is_file() else []
        return script.is_file() and any(f'"{script.name}"' in rule for rule in rules)
    m = re.match(r"^difftest (\S+) (\S+)$", name)
    if m:
        text = (ROOT / "tools" / "python" / "difftest.py").read_text()
        return re.search(r'"' + re.escape(m.group(1)) + r'": \{.*?"' + re.escape(m.group(2)) + r'":', text, re.S) is not None
    fn = re.compile(r"\bfn " + re.escape(name) + r"\b")
    places = crate_files(crate, {".rt"}) if crate else []
    places += [p for p in (ROOT / "tests").rglob("*.rt")]
    return any(fn.search(p.read_text(errors="replace")) for p in places)


def ledgers():
    """Every ledger's path and the crate it belongs to (None for the stack's)."""
    names = CRATES if CRATES is not None else crate_dirs()
    out = sorted((crate_base(n) / "PROOFS.md", n) for n in names if (crate_base(n) / "PROOFS.md").exists())
    stack = ROOT / "docs" / "PROOFS.md"
    if stack.exists():
        out.append((stack, None))
    return out


def load(paths=None):
    """All claims, by id, and the errors found in reading and checking them."""
    claims, errors = {}, []
    for path, crate in paths if paths is not None else ledgers():
        shown = path.relative_to(ROOT) if ROOT in path.parents else path
        found, errs = parse_ledger(str(shown), path.read_text())
        errors += errs
        for c in found:
            if c.id in claims:
                errors.append(f"{c.where}: `{c.id}` is also at {claims[c.id].where}")
                continue
            if crate is not None and not c.id.startswith(crate + "."):
                errors.append(f"{c.where}: `{c.id}` isn't the crate's (`{crate}.…`)")
            if c.level == "composed" and crate is not None:
                errors.append(f"{c.where}: `composed` is for docs/PROOFS.md's claims")
            if c.level in ("proved", "assuming") and crate is not None and not theorem_exists(crate, c.name):
                errors.append(f"{c.where}: `{c.name}` is no function with an `ensures` and no public theorem of {crate}")
            if c.level == "checked" and not check_exists(crate, c.name):
                errors.append(f"{c.where}: `{c.name}` is no test function and no difftest operation")
            claims[c.id] = c
    for c in claims.values():
        for r in c.rests:
            if r not in claims:
                errors.append(f"{c.where}: it rests on `{r}`, which no ledger has")
        if c.level == "composed" and not c.rests:
            errors.append(f"{c.where}: a `composed` claim rests on its parts, and names none")
    return claims, errors


def transitive(claims):
    """Each claim's transitive level: the weakest over it and what it rests on. A cycle is open."""
    memo, busy = {}, set()

    def go(cid):
        if cid in memo:
            return memo[cid]
        if cid in busy or cid not in claims:
            return "open"
        busy.add(cid)
        c = claims[cid]
        levels = [] if c.level == "composed" else [c.level]
        levels += [go(r) for r in c.rests]
        busy.discard(cid)
        memo[cid] = max(levels or ["proved"], key=LEVELS.index)
        return memo[cid]

    return {cid: go(cid) for cid in claims}


def summary(claims, levels):
    lines = []
    for level in LEVELS:
        ids = sorted(cid for cid in claims if levels[cid] == level)
        lines.append(f"{level}: {len(ids)}")
    stack = [cid for cid in claims if claims[cid].where.startswith(str(pathlib.Path("docs") / "PROOFS.md"))]
    for cid in sorted(stack):
        lines.append(f"  {cid}: {levels[cid]}")
    return "\n".join(lines)


def explain(claims, levels, cid, depth=0, seen=None):
    seen = set() if seen is None else seen
    c = claims[cid]
    out = [f"{'  ' * depth}{cid}: {c.status} (all under it: {levels[cid]})"]
    if cid in seen:
        return out
    seen.add(cid)
    for r in c.rests:
        if r in claims:
            out += explain(claims, levels, r, depth + 1, seen)
        else:
            out.append(f"{'  ' * (depth + 1)}{r}: missing")
    return out


CONTRACT = re.compile(r"\bpub fn ([A-Za-z_][A-Za-z0-9_]*)\b(.*?)\n[ \t]*\{[ \t]*\n", re.S)


def contract_names(text):
    """The public functions with an `ensures` clause in one file's text."""
    out = []
    for m in CONTRACT.finditer(text):
        signature = re.split(r"\bfn ", m.group(2), maxsplit=1)[0]
        if re.search(r"\bensures\b", signature):
            out.append(m.group(1))
    return out


def counted(rel):
    """Whether a file under a crate holds contracts a ledger tracks: not tests, not a driver."""
    return not ("tests" in rel.parts or rel.name.endswith("_tests.rt") or rel.parts[0] == "driver")


def contracts(crate):
    """The crate's public functions with an `ensures` clause, outside tests: (name, file)."""
    out = []
    for path in sorted(crate_files(crate, {".rt"})):
        if counted(path.relative_to(crate_base(crate))):
            out += [(n, path.relative_to(ROOT)) for n in contract_names(path.read_text(errors="replace"))]
    return out


def contracts_at(rev, crate):
    """The names of the crate's contracts at the git revision `rev`."""
    git = lambda *a: subprocess.run(["git", "-C", str(ROOT), *a], capture_output=True, text=True).stdout
    names = set()
    for f in git("ls-tree", "-r", "--name-only", rev, crate_rel(crate)).split():
        rel = pathlib.PurePosixPath(f).relative_to(crate_rel(crate))
        if f.endswith(".rt") and counted(rel):
            names |= set(contract_names(git("show", f"{rev}:{f}")))
    return names


def missing(since=None):
    """For each crate with a ledger, the contracts that no row of it names; with `since`, only those
    the crate didn't have at that revision."""
    out = []
    for path, crate in ledgers():
        if crate is None:
            continue
        cited = set(ticked(path.read_text()))
        cited |= {c.split("::")[-1] for c in cited}
        old = contracts_at(since, crate) if since else set()
        for name, where in contracts(crate):
            if name not in cited and name not in old:
                out.append((crate, name, where))
    return out


def main():
    ap = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    ap.add_argument("--claim", help="print one claim and what it rests on")
    ap.add_argument("--missing", action="store_true", help="list the contracts no ledger row cites")
    ap.add_argument("--since", help="with --missing, only the contracts added since this git revision")
    args = ap.parse_args()
    if args.missing:
        found = missing(args.since)
        for crate, name, where in found:
            print(f"{crate}: `{name}` ({where}) has a contract and no ledger row")
        print(f"{len(found)} contracts without a ledger row")
        return 0
    claims, errors = load()
    for e in errors:
        print(f"error: {e}", file=sys.stderr)
    levels = transitive(claims)
    if args.claim:
        if args.claim not in claims:
            sys.exit(f"error: no claim `{args.claim}`")
        print("\n".join(explain(claims, levels, args.claim)))
    else:
        print(f"{len(claims)} claims in {len(ledgers())} ledgers")
        print(summary(claims, levels))
    return 1 if errors else 0


if __name__ == "__main__":
    sys.exit(main())
