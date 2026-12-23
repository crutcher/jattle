"""Applies the mechanical fixes a crate's `.dev` output names, and runs `.dev` again until none is left.

- **Imports** (spill 002, 115 build cycles): AnTT's "not in scope" errors name the line to add, "add
  `from std.Bool use false`". The name goes into a one-line `from M use ...` already in the file's
  header, or a new `from M use name` line goes after the header's last import.
- **Declaration order** (spill 031, about 30 build cycles): "the file declares it further down, at line
  N" means a name is used above its definition. The definition's block (its comments, signature and
  clauses, to the next blank line) moves above the top-level block that uses it. A definition inside a
  `mutual` block or a record is left alone, as is one that would move twice.

    tools/python/fix_dev.py //crates/verne/eval:eval [--only PREFIX] [--dry-run]
    tools/python/fix_dev.py --from OUTPUT.txt [--dry-run]     # a saved .dev output, applied once

It prints each fix, and exits 0. Errors of other kinds are left for you.
"""

import argparse
import os
import re
import sys

from toolkit import ROOT

ANSI = re.compile(r"\x1b\[[0-9;]*m")
ADD = re.compile(r"add `from ([^`\s]+) use ([^`,\s]+)`")
LATER = re.compile(r"`([^`]+)` is not in scope: the file declares it further down, at line (\d+)")
USE = re.compile(r"^\s*-->\s*([^:\s]+\.antt):(\d+):\d+")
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


def misordered(text):
    """The (file, name, declared line, used line) of each declaration-order error, once each."""
    out, pending = [], None
    for line in ANSI.sub("", text).splitlines():
        if line.startswith("error:"):
            m = LATER.search(line)
            pending = (m.group(1), int(m.group(2))) if m else None
            continue
        w = USE.match(line)
        if w and pending:
            item = (w.group(1), pending[0], pending[1], int(w.group(2)))
            if not any(o[0] == item[0] and o[1] == item[1] for o in out):
                out.append(item)
            pending = None
    return out


def top_block(lines, k):
    """The [start, end) of the paragraph holding line index `k`: a top-level definition's comments,
    signature and clauses run without a blank line, and blank lines part definitions."""
    start = k
    while start > 0 and lines[start - 1].strip():
        start -= 1
    end = k
    while end < len(lines) and lines[end].strip():
        end += 1
    return start, end


def move_up(lines, declared, used):
    """`lines` with the definition at line `declared` (from 1) moved above the top-level block that holds
    line `used`; unchanged if the definition is indented (in a `mutual` block or a record), or is
    already above."""
    d, u = declared - 1, used - 1
    if not (0 <= d < len(lines)) or not (0 <= u < len(lines)) or not lines[d] or lines[d][0] in " \t":
        return lines
    ds, de = top_block(lines, d)
    us, _ = top_block(lines, u)
    if ds <= us:
        return lines
    block = lines[ds:de]
    rest = lines[:ds] + lines[de + 1 if de < len(lines) and not lines[de].strip() else de:]
    return rest[:us] + block + [""] + rest[us:]


def apply_order(items, dry_run=False, root=ROOT):
    """Moves each misordered definition up; gives the moves made, as `file: name above line N`."""
    done, moved = [], set()
    for path, name, declared, used in items:
        full = path if os.path.isabs(path) else os.path.join(root, path)
        if (path, name) in moved or not os.path.exists(full):
            continue
        with open(full, encoding="utf-8") as f:
            lines = f.read().split("\n")
        new = move_up(lines, declared, used)
        if new != lines:
            moved.add((path, name))
            done.append(f"{path}: {name} moved above line {used}")
            if not dry_run:
                with open(full, "w", encoding="utf-8") as f:
                    f.write("\n".join(new))
            break  # one move a round: the lines the other errors name have shifted
    return done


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
    ap.add_argument("target", nargs="?", help="a Bazel target, as //PACKAGE:NAME")
    ap.add_argument("--only", default="", help="the .dev run's --only prefix")
    ap.add_argument("--from", dest="source", help="a saved .dev output to apply, once")
    ap.add_argument("--dry-run", action="store_true", help="print what would be added")
    args = ap.parse_args(argv)
    if args.source:
        with open(args.source, encoding="utf-8") as f:
            text = f.read()
        for line in apply(wanted(text), args.dry_run) + apply_order(misordered(text), args.dry_run):
            print(line)
        return 0
    if not args.target:
        ap.error("give a target, or --from")
    from devout import run
    seen = set()
    for _ in range(20):
        text = run(args.target, args.only)
        done = apply(wanted(text), args.dry_run) or apply_order(misordered(text), args.dry_run)
        for line in done:
            print(line)
        if not done or args.dry_run or any(d in seen for d in done):
            break
        seen.update(done)
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
