#!/usr/bin/env python3
"""ADR 0001's fixed cases (#142): where Verne deliberately differs from Julia, in one list. Their
write-ups and index are in variants/.

    tools/python/adr_cases.py           print the cases, and where each is encoded
    tools/python/adr_cases.py --check   check that each case's write-up exists, that variants/README.md's table is this
                                 list, and that every place named cites its case

A case is set aside, tested or explained in several places: the spec tools' comparisons, the
difftest's generators, the conformance tests and the crates' tests. Each place cites the case by its
number (`case 0002`, or `cases 0002 and 0003`) or links its write-up, so a case added here and not there, or there and not
here, shows up.
"""
import argparse
import pathlib
import re
import sys

from toolkit import ROOT
from crate_dirs import crate_dir, crate_dirs, crate_path, label

ADR = ROOT / "variants"  # the write-ups, and the index whose table this list makes (variants/README.md)

# (number, write-up, issue, what Julia gets wrong, the places that encode it)
CASES = [
    ("0001", "0001-overlong-utf8-after-word.md", 45,
     "The lexer throws on a word followed by an overlong UTF-8 encoding (closed: fixed in Julia 1.14)",
     [f"{crate_path('lexer')}/README.md"]),
    ("0002", "0002-prime-after-closing-delimiter.md", 47,
     "A `'` after a closing quote opens a character, swallowing the code after it",
     ["tools/python/spec_lex.py", "tools/python/spec_parse.py", "tools/python/difftest.py", "tests/conformance/fixed/README.md", f"{crate_path('lexer')}/README.md"]),
    ("0003", "0003-prime-after-suffixed-prime.md", 370,
     "A `'` after a suffixed adjoint opens a character, swallowing the code after it (new in 1.14)",
     ["tools/python/spec_lex.py", "tests/conformance/fixed/README.md"]),
    ("0004", "0004-unsound-tuples-of-unions.md", 540,
     "`<:` is unsound on tuples of unions",
     [f"{crate_path('types')}/src/subtype/tests.rt", f"{crate_path('types')}/PROOFS.md"]),
    ("0005", "0005-no-vararg-length-split.md", 579,
     "`<:` doesn't split a `Vararg` on the left by length",
     [f"{crate_path('types')}/src/subtype/tests.rt", f"{crate_path('types')}/PROOFS.md"]),
    ("0006", "0006-kind-cover-over-tuples.md", 598,
     "`<:` isn't transitive through `Type{T}`'s kind cover over tuples",
     [f"{crate_path('types')}/src/subtype/tests.rt", f"{crate_path('types')}/PROOFS.md"]),
]


def table():
    """The ADR's table of cases, as this list makes it."""
    rows = ["| Case | Bug | Issue |", "|---|---|---|"]
    rows += [f"| [{n}]({f}) | {what} | #{issue} |" for n, f, issue, what, _ in CASES]
    return "\n".join(rows)


def cited(text, number, writeup):
    """Whether a text cites case `number`: `case NNNN`, `cases …NNNN…` in a list, or a link to its write-up."""
    return writeup in text or re.search(r"\bcases? (?:\d{4}(?:,| and|,? and) )*" + number + r"\b", text) is not None


def check():
    """The problems found, as lines."""
    problems = []
    for n, f, issue, _, places in CASES:
        if not (ADR / f).is_file():
            problems.append(f"case {n}: no write-up {ADR.relative_to(ROOT) / f}")
        for place in places:
            path = ROOT / place
            if not path.is_file():
                problems.append(f"case {n}: {place} doesn't exist")
            elif not cited(path.read_text(errors="replace"), n, f):
                problems.append(f"case {n}: {place} doesn't cite it (`case {n}`)")
    readme = (ADR / "README.md").read_text()
    if table() not in readme:
        problems.append("variants/README.md: its table of cases isn't tools/python/adr_cases.py's (`--table` prints it)")
    files = sorted(p.name for p in ADR.glob("[0-9][0-9][0-9][0-9]-*.md"))
    listed = sorted(f for _, f, _, _, _ in CASES)
    for extra in set(files) - set(listed):
        problems.append(f"{extra}: a write-up that tools/python/adr_cases.py doesn't list")
    return problems


def main():
    ap = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    ap.add_argument("--check", action="store_true", help="check the cases against the ADR and the places")
    ap.add_argument("--table", action="store_true", help="print variants/README.md's table of cases")
    args = ap.parse_args()
    if args.table:
        print(table())
        return 0
    if args.check:
        problems = check()
        for p in problems:
            print(f"error: {p}")
        print(f"{len(CASES)} cases" + ("" if problems else ", each written up, in variants/README.md's table, and cited where it is encoded"))
        return 1 if problems else 0
    for n, f, issue, what, places in CASES:
        print(f"{n} (#{issue}): {what}\n    {', '.join(places)}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
