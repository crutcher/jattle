#!/usr/bin/env python3
"""Summarizes the open goals of a Rattle crate's proofs, with the facts each goal may use.

    tools/goals.py //crates/nat:nat                 run the crate's .dev target, and summarize
    tools/goals.py //crates/nat:nat --only add_     only the functions whose names start so
    tools/goals.py --from FILE                      summarize output saved earlier
    tools/goals.py ... --skeleton                   also print an answer to fill in for each goal
    tools/goals.py ... --full GOAL                  print one goal's whole context, as Rattle gave it

For each goal, it lists the facts by name with their fields, as an answer cites them (`known.limb.ensures.value`).
Errors that aren't open goals (syntax, types, a failed `grind`) are printed as they are.
"""

import argparse
import re
import subprocess
import sys

ANSI = re.compile(r"\x1b\[[0-9;]*m")


def run(target, only):
    """The .dev output of a target, without colour."""
    cmd = ["bazel", "run", target + ".dev", "--"]
    if only:
        cmd += ["--only", only]
    done = subprocess.run(cmd, capture_output=True, text=True)
    return ANSI.sub("", done.stdout + done.stderr)


def top_level(text, sep=";"):
    """Splits `text` at `sep` where no bracket is open."""
    parts, depth, start = [], 0, 0
    for i, c in enumerate(text):
        if c in "{([⟦":
            depth += 1
        elif c in "})]⟧":
            depth -= 1
        elif c == sep and depth == 0:
            parts.append(text[start:i])
            start = i + 1
    parts.append(text[start:])
    return [p.strip() for p in parts if p.strip()]


def fields(body, prefix=""):
    """The field paths of a record type `{ a : T; b : { c : U; } }`, or of a clause list `⟦value : ..; trimmed : ..⟧`."""
    body = body.strip()
    out = []
    if body.startswith("⟦"):
        inner = body[1:body.index("⟧")] if "⟧" in body else body[1:]
        names = [p.split(" : ", 1)[0].strip() for p in top_level(inner)]
        if all(re.fullmatch(r"[\w-]+", n) for n in names) and len(names) > 1:
            return [prefix + n for n in names]
        return [prefix.rstrip(".")] if prefix else []
    if not body.startswith("{"):
        return [prefix.rstrip(".")] if prefix else []
    inner = body[1:body.rindex("}")] if "}" in body else body[1:]
    for part in top_level(inner):
        if " : " not in part:
            if re.fullmatch(r"[\w-]+", part):
                out.append(prefix + part)
            continue
        name, typ = part.split(" : ", 1)
        name = name.strip()
        if not re.fullmatch(r"[\w-]+", name):
            continue
        typ = typ.strip()
        if typ.startswith("{") or typ.startswith("⟦"):
            sub = fields(typ, prefix + name + ".")
            out.extend(sub or [prefix + name])
        else:
            out.append(prefix + name)
    return out


FACT = re.compile(r"^ {6}([\w-]+) : (.*)$")
GOAL = re.compile(r"^ {4}goal ([\w-]+), line (\d+) : (.*)$")
ERROR = re.compile(r"^error: `([\w-]+)` has goals that its tactic doesn't prove")
SKIP = {"this-call", "target", "target-width", "wide_words"}


def parse(text):
    """Yields ('goals', function, location, [(goal, line, claim, facts, block)]) and ('error', text)."""
    lines = text.splitlines()
    i = 0
    while i < len(lines):
        line = lines[i]
        m = ERROR.match(line)
        if m:
            fn = m.group(1)
            loc = lines[i + 1].strip().lstrip("-> ").strip() if i + 1 < len(lines) else ""
            facts, goals, block = {}, [], []
            i += 1
            while i < len(lines) and not lines[i].startswith("error") and "answer each goal" not in lines[i]:
                l = lines[i]
                block.append(l)
                g = GOAL.match(l)
                f = FACT.match(l)
                if g:
                    goals.append((g.group(1), g.group(2), g.group(3), dict(facts), list(block)))
                elif l.strip().startswith("-- no longer known:"):
                    for gone in l.split(":", 1)[1].split(","):
                        facts.pop(gone.strip(), None)
                elif f and f.group(1) not in SKIP:
                    facts[f.group(1)] = fields(f.group(2), f.group(1) + ".") or [f.group(1)]
                i += 1
            yield ("goals", fn, loc, goals)
            continue
        if line.startswith("error"):
            chunk = [line]
            i += 1
            while i < len(lines) and not lines[i].startswith("error") and lines[i].strip():
                chunk.append(lines[i])
                i += 1
            yield ("error", "\n".join(chunk))
            continue
        i += 1


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("target", nargs="?")
    ap.add_argument("--only")
    ap.add_argument("--from", dest="source")
    ap.add_argument("--skeleton", action="store_true")
    ap.add_argument("--full")
    args = ap.parse_args()
    if args.source:
        text = ANSI.sub("", open(args.source).read())
    elif args.target:
        text = run(args.target, args.only)
    else:
        ap.error("give a target or --from FILE")

    crate = args.target.rsplit(":", 1)[-1] if args.target else "CRATE"
    count = 0
    needs = []
    for item in parse(text):
        if item[0] == "error":
            print(item[1])
            print()
            continue
        _, fn, loc, goals = item
        print(f"{fn}  ({loc})")
        for goal, line, claim, facts, block in goals:
            count += 1
            name = f"{fn}-{goal}"
            needs.append(name)
            if args.full == goal or args.full == name:
                print("\n".join(block))
                continue
            print(f"  {goal}, line {line}")
            print(f"    claim: {claim[:300]}")
            for fact, paths in facts.items():
                print(f"    {fact}: {', '.join(p.split('.', 1)[1] if '.' in p else p for p in paths)}")
        print()
    if args.skeleton and needs:
        print(f"from Rattle.{crate}.crate.needs use\n    " + ", ".join(n + "-goal" for n in needs))
        for n in needs:
            print(f"\npub {n} {{𝓁}} : {n}-goal {{𝓁}}\n{n} known = ?")
    print(f"{count} open goal(s)" if count else "no open goals")
    return 1 if count else 0


if __name__ == "__main__":
    sys.exit(main())
