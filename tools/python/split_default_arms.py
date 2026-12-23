"""Reshapes positional default-arm proofs when a data type gains a constructor at its end.

    python3 tools/python/split_default_arms.py [--pattern REGEX] [--at LINE]... FILE...
    python3 tools/python/split_default_arms.py --insert POS --at LINE... FILE...

A proof that matches on a value's constructors through a generated `…in_default….is` fact cases on a
sum, `inl` for each named constructor and `inr^k x` for the rest. When the type gains a constructor
(a new `Value` or `Exception` variant: #653, #771, #792), the sum grows by one, and each such `elim`'s
last alternative `inr^k x ↦ rhs` must split into `inr^(k-1) (inr (inl x)) ↦ rhs` and
`inr^(k+1) x ↦ rhs`, the same right side in both. This does that for every `elim FACT [` whose fact
matches `--pattern` (default: any `…in_default….is`), keeping each list's layout, and prints how many
lists it split in each file. `--at LINE` (repeatable) splits only the lists whose `elim` starts on those
lines: a file can case on two types' defaults under one fact name, and only the grown type's lists
split (the trial names their lines). Run it, then the crates' trials: an arm whose right side used the old
shape needs a hand fix, and the trial says where.

`--insert POS` is for a constructor matched in the middle of a `match`, whose branch list
(`elim known.match-r.branch [ … ]`, at the `--at` lines) gains an alternative at position `POS`
(from 0): each later alternative's `inr^k (inl x)` becomes `inr^(k+1) (inl x)`, the last `inr^k x`
becomes `inr^(k+1) x`, and the new one is `inr^POS (inl x) ↦ grind`, for the trial to refine.
"""

import argparse
import pathlib
import re
import sys

DEFAULT_PATTERN = r"[\w.\-]*in_default[\w\-]*\.is"


def wrap(k, inner):
    """`inr (` k times around `inner`."""
    return "inr (" * k + inner + ")" * k


def top_level_bars(body):
    """The positions of the `|` that separate a list's alternatives, outside any bracket."""
    depth, bars = 0, []
    for j, c in enumerate(body):
        if c in "([":
            depth += 1
        elif c in ")]":
            depth -= 1
        elif c == "|" and depth == 0:
            bars.append(j)
    return bars


def split(text, pattern=DEFAULT_PATTERN, lines=None):
    """`text` with each matching `elim`'s last alternative split in two, and how many it split."""
    out, pos, n = [], 0, 0
    for m in re.finditer(r"elim " + pattern + r" \[", text):
        if m.start() < pos:
            continue
        if lines is not None and text.count("\n", 0, m.start()) + 1 not in lines:
            continue
        start = m.end()
        depth, i = 1, start
        while depth:
            c = text[i]
            if c in "([":
                depth += 1
            elif c in ")]":
                depth -= 1
            i += 1
        end = i - 1
        body = text[start:end]
        bars = top_level_bars(body)
        if not bars:
            raise ValueError(f"no alternatives in the list at offset {start}")
        last = body[bars[-1]:]
        pm = re.match(r"\|\s*((?:inr \()*)inr (\w+)(\)*)\s*↦", last)
        if not pm:
            raise ValueError(f"the last alternative isn't `inr^k x ↦ …`: {last[:80]!r}")
        k = pm.group(1).count("inr (")
        var = pm.group(2)
        rhs = last[pm.end():]
        a = f"| {wrap(k, 'inr (inl ' + var + ')')} ↦{rhs.rstrip()}"
        b = f"| {wrap(k + 1, 'inr ' + var)} ↦{rhs.rstrip()}"
        trail = rhs[len(rhs.rstrip()):]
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


ARM = r"\|\s*((?:inr \()*)(inl |inr )?(\w+)(\)*)\s*↦"


def insert(text, lines, position):
    """`text` with the lists at `lines` given a new alternative at `position`, and how many it changed."""
    out, pos, n = [], 0, 0
    for m in re.finditer(r"elim [\w.\-]+ \[", text):
        if m.start() < pos or text.count("\n", 0, m.start()) + 1 not in lines:
            continue
        start = m.end()
        depth, i = 1, start
        while depth:
            c = text[i]
            if c in "([":
                depth += 1
            elif c in ")]":
                depth -= 1
            i += 1
        end = i - 1
        body = text[start:end]
        bars = top_level_bars(body) + [len(body)]
        alts = [body[bars[j]:bars[j + 1]] for j in range(len(bars) - 1)]
        if position >= len(alts):
            raise ValueError(f"the list at offset {start} has {len(alts)} alternatives")
        new_alts = []
        for j, alt in enumerate(alts):
            am = re.match(ARM, alt)
            if not am:
                raise ValueError(f"not an `inr^k (inl x)` alternative: {alt[:80]!r}")
            k, tag, var = am.group(1).count("inr ("), am.group(2) or "", am.group(3)
            if j == position:
                gap = alt[len(alt.rstrip()):] if "\n" in alt else " "
                new_alts.append("| " + ("inr (" * position) + "inl " + var + (")" * position) + " ↦ grind" + gap)
            if j >= position:
                # `inr^k (X)`, with `X` one of `inl v`, `inr v` and `v`, gains one `inr`.
                head = "inr (" * (k + 1) + tag + var + ")" * (k + 1)
                alt = "| " + head + " ↦" + alt[am.end():]
            new_alts.append(alt)
        out.append(text[pos:start] + body[:bars[0]] + "".join(new_alts))
        pos = end
        n += 1
    out.append(text[pos:])
    return "".join(out), n


def main(argv):
    parser = argparse.ArgumentParser(description=__doc__.split("\n\n")[0])
    parser.add_argument("--pattern", default=DEFAULT_PATTERN, help="the facts whose lists to split (a regex)")
    parser.add_argument("--at", type=int, action="append", help="only the lists starting on this line")
    parser.add_argument("--insert", type=int, help="give the lists at --at a new alternative at this position")
    parser.add_argument("files", nargs="+")
    args = parser.parse_args(argv)
    if args.insert is not None and not args.at:
        parser.error("--insert needs --at")
    for f in args.files:
        p = pathlib.Path(f)
        if args.insert is not None:
            new, n = insert(p.read_text(), set(args.at), args.insert)
            p.write_text(new)
            print(f, n, "lists given an alternative")
            continue
        new, n = split(p.read_text(), args.pattern, set(args.at) if args.at else None)
        p.write_text(new)
        print(f, n, "lists split")


if __name__ == "__main__":
    main(sys.argv[1:])
