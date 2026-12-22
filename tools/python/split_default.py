#!/usr/bin/env python3
"""Split the default case of answers by branch when a data type gains constructors.

A Rattle `match` with a default arm (`_ =>`) gives each answer by branch a fact `w.in_default-X.is`
whose alternatives are the constructors the arm covers, as a nested `Either`:
`| inl d ↦ … | inr (inl d) ↦ … | inr (inr d) ↦ …`. A new constructor that the arm also covers adds
one alternative, so every such `elim` must split its last one: `| inr^k d ↦ rhs` becomes
`| inr^k (inl d) ↦ rhs` and `| inr^(k+1) d ↦ rhs`. Done by hand, it is a cycle of edits per list
(#653, #656); this does it to each list, the same right side in both new alternatives.

    tools/python/split_default.py FILE...                     every `in_default` list, once
    tools/python/split_default.py --name in_default-r FILE    only the lists of that fact
    tools/python/split_default.py --times 2 FILE              two new constructors

Only lists whose last alternative is a variable under `inr`s are split; any other shape is an error
that names where it is, and the file is left as it was.
"""
import argparse
import pathlib
import re
import sys


def wrap(k, inner):
    return "inr (" * k + inner + ")" * k


def _close(text, start):
    """The index of the `]` that closes the bracket opened just before `start`."""
    depth, i = 1, start
    while depth:
        c = text[i]
        if c in "([":
            depth += 1
        elif c in ")]":
            depth -= 1
        i += 1
    return i - 1


def split_once(text, name=None):
    """`text` with the last alternative of each matching `in_default` list split; and how many."""
    pattern = r"elim [\w.\-]*\.?" + (re.escape(name) if name else r"in_default[\w\-]*") + r"\.is \["
    out, pos, n = [], 0, 0
    for m in re.finditer(pattern, text):
        if m.start() < pos:
            continue
        start = m.end()
        end = _close(text, start)
        body = text[start:end]
        depth, bars = 0, []
        for j, c in enumerate(body):
            if c in "([":
                depth += 1
            elif c in ")]":
                depth -= 1
            elif c == "|" and depth == 0:
                bars.append(j)
        if not bars:
            raise ValueError(f"no alternatives at offset {m.start()}")
        last = body[bars[-1]:]
        pm = re.match(r"\|\s*((?:inr \()*)inr \(?(\w+)\)?(\)*)\s*↦", last)
        if not pm or pm.group(2) in ("inl", "inr"):
            line = text.count("\n", 0, start + bars[-1]) + 1
            raise ValueError(f"line {line}: the last alternative isn't `inr … x ↦`: {last[:60]!r}")
        k = pm.group(1).count("inr (")
        var = pm.group(2)
        rhs = last[pm.end():]
        trail = rhs[len(rhs.rstrip()):]
        a = f"| {wrap(k, 'inr (inl ' + var + ')')} ↦{rhs.rstrip()}"
        b = f"| {wrap(k + 1, 'inr ' + var)} ↦{rhs.rstrip()}"
        before = body[:bars[-1]]
        line_start = before.rfind("\n")
        if line_start >= 0 and before[line_start + 1:].strip() == "":
            new_last = a + "\n" + before[line_start + 1:] + b + trail
        else:
            new_last = a + " " + b + trail
        out.append(text[pos:start] + before + new_last)
        pos = end
        n += 1
    out.append(text[pos:])
    return "".join(out), n


def split(text, name=None, times=1):
    total = 0
    for _ in range(times):
        text, n = split_once(text, name)
        total += n
    return text, total


def main(argv):
    ap = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    ap.add_argument("--name", help="only the lists of this fact (e.g. in_default-r)")
    ap.add_argument("--times", type=int, default=1, help="how many constructors were added")
    ap.add_argument("files", nargs="+")
    args = ap.parse_args(argv)
    for f in args.files:
        p = pathlib.Path(f)
        try:
            new, n = split(p.read_text(), args.name, args.times)
        except ValueError as e:
            print(f"{f}: {e}", file=sys.stderr)
            return 1
        p.write_text(new)
        print(f"{f}: {n} alternatives split")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
