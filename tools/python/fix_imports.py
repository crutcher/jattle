"""Adds the imports a crate's `.dev` output asks for (spill 002: 115 build cycles lost to them).

AnTT's "not in scope" errors name the exact line to add: "add `from std.Bool use false`". This
reads those errors and applies them to the `.antt` files they point at:
- it adds the name to a one-line `from M use ...` already in the file's header;
- otherwise it inserts `from M use name` after the header's last import.
Then it runs `.dev` again, until no such error is left (at most five rounds).

    tools/python/fix_imports.py //crates/eval:eval [--only PREFIX] [--dry-run]
    tools/python/fix_imports.py --from OUTPUT.txt [--dry-run]     # a saved .dev output, applied once

It prints each import it adds, and exits 0. Errors of other kinds are left for you.
"""

import argparse
import os
import re
import sys

from toolkit import ROOT

ANSI = re.compile(r"\x1b\[[0-9;]*m")
ADD = re.compile(r"add `from ([^`\s]+) use ([^`,\s]+)`")
WHERE = re.compile(r"^\s*-->\s*([^:\s]+\.antt):\d+:\d+")
IMPORT = re.compile(r"^(from \S+ use|use \S+)")


def wanted(text):
    """The (file, module, name) triples the errors in a `.dev` output ask for, in order, once each."""
    out, pending = [], None
    for line in ANSI.sub("", text).splitlines():
        if line.startswith("error:"):
            m = ADD.search(line)
            pending = (m.group(1), m.group(2)) if m else None
            continue
        w = WHERE.match(line)
        if w and pending:
            item = (w.group(1), pending[0], pending[1])
            if item not in out:
                out.append(item)
            pending = None
    return out


def header_end(lines):
    """The index after the header's last import line (and its indented continuation lines), or after a
    `mod … where` line, or 0."""
    last, i = None, 0
    while i < len(lines):
        line = lines[i]
        if IMPORT.match(line):
            j = i + 1
            while j < len(lines) and lines[j].startswith((" ", "\t")) and lines[j].strip():
                j += 1
            last, i = j, j
            continue
        if line.startswith("mod ") and line.rstrip().endswith("where"):
            last = i + 1
        elif line.strip() and not line.startswith("--") and not line.startswith("mod "):
            break
        i += 1
    return last if last is not None else 0


def add_import(lines, module, name):
    """`lines` with `name` imported from `module`; unchanged if it already is."""
    prefix = f"from {module} use "
    end = header_end(lines)
    for k in range(end):
        line = lines[k]
        if not line.startswith(prefix):
            continue
        continued = k + 1 < len(lines) and lines[k + 1].startswith((" ", "\t")) and lines[k + 1].strip()
        names = [n.strip() for n in line[len(prefix):].split(",")]
        if name in names:
            return lines
        if not continued and len(line) + len(name) + 2 <= 120:
            return lines[:k] + [line.rstrip() + ", " + name] + lines[k + 1:]
    return lines[:end] + [prefix + name] + lines[end:]


def apply(items, dry_run=False, root=ROOT):
    """Applies the imports to their files; gives the ones added, as `file: from M use name`."""
    done = []
    for path, module, name in items:
        full = path if os.path.isabs(path) else os.path.join(root, path)
        if not os.path.exists(full):
            continue
        with open(full, encoding="utf-8") as f:
            lines = f.read().split("\n")
        new = add_import(lines, module, name)
        if new != lines:
            done.append(f"{path}: from {module} use {name}")
            if not dry_run:
                with open(full, "w", encoding="utf-8") as f:
                    f.write("\n".join(new))
    return done


def main(argv):
    ap = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    ap.add_argument("target", nargs="?", help="a Bazel target, as //crates/eval:eval")
    ap.add_argument("--only", default="", help="the .dev run's --only prefix")
    ap.add_argument("--from", dest="source", help="a saved .dev output to apply, once")
    ap.add_argument("--dry-run", action="store_true", help="print what would be added")
    args = ap.parse_args(argv)
    if args.source:
        with open(args.source, encoding="utf-8") as f:
            for line in apply(wanted(f.read()), args.dry_run):
                print(line)
        return 0
    if not args.target:
        ap.error("give a target, or --from")
    from devout import run
    for _ in range(5):
        added = apply(wanted(run(args.target, args.only)), args.dry_run)
        for line in added:
            print(line)
        if not added or args.dry_run:
            break
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
