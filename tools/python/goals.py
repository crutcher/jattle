#!/usr/bin/env python3
"""Summarizes the open goals of a Rattle crate's proofs, with the facts each goal may use.

    tools/python/goals.py //crates/math/nat:nat                 run the crate's .dev target, and summarize
    tools/python/goals.py //crates/math/nat:nat --only add_     only the functions whose names start so
    tools/python/goals.py --from FILE                      summarize output saved earlier
    tools/python/goals.py ... --skeleton                   also print an answer to fill in for each goal
    tools/python/goals.py ... --full GOAL                  print one goal's whole context, as Rattle gave it

For each goal, it lists the facts by name with their fields, as an answer cites them (`known.limb.ensures.value`).
Errors that aren't open goals (syntax, types, a failed `grind`) are printed as they are.
"""

import argparse
import sys

from devout import ANSI, parse, run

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
