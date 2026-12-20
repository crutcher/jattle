#!/usr/bin/env python3
"""Mutation testing for proofs: is each contract strong enough to refuse a wrong body?

    tools/mutants.py //crates/nat:nat crates/nat/src/lib.rt                 30 mutants at random
    tools/mutants.py //crates/nat:nat crates/nat/src/lib.rt --fn shr        only in `fn shr`
    tools/mutants.py //crates/nat:nat crates/nat/src/lib.rt --all --list    list them, and build none
    tools/mutants.py //crates/check:check crates/check/src/lib.rt --test //crates/check:check_test
                                                                            also run the crate's tests
    tools/mutants.py //crates/nat:nat crates/nat/src/lib.rt --check-known   check the known-survivors list

It makes small changes to the code, one at a time (a comparison, an operator, a negation, a literal),
and builds the target with each. A proved crate should refuse every one: a change that still proves
("survives") shows a contract that says too little, or code whose result doesn't depend on it. Some
survivors are equivalent to the original, such as `i < n` for `i != n` in a loop that counts up to n;
read each one.

Contracts, ghost code, comments and tests are left alone. The file is restored after each build, and
on any exit. A build that runs past `--timeout` counts as neither.

Survivors that mean the same as the original are listed, with the reason, in tests/mutants/NAME.txt
(NAME is the target's name), one a line: `operator | the changed line | why`. A listed survivor
doesn't fail the run, and a listed mutant that is now killed is reported, so that the list stays true.
"""

import argparse
import pathlib
import random
import re
import signal
import subprocess
import sys

ROOT = pathlib.Path(__file__).resolve().parent.parent

# (name, pattern, replacement). A pattern matches within one line of code. Each match is one mutant.
OPERATORS = [
    ("lt-to-le", r"(?<=\s)<(?=\s)", "<="),
    ("le-to-lt", r"(?<=\s)<=(?=\s)", "<"),
    ("gt-to-ge", r"(?<=\s)>(?=\s)", ">="),
    ("ge-to-gt", r"(?<=\s)>=(?=\s)", ">"),
    ("eq-to-ne", r"(?<=\s)==(?=\s)", "!="),
    ("ne-to-eq", r"(?<=\s)!=(?=\s)", "=="),
    ("and-to-or", r"(?<=\s)&&(?=\s)", "||"),
    ("or-to-and", r"(?<=\s)\|\|(?=\s)", "&&"),
    ("plus-to-minus", r"(?<=\s)\+(?=\s)", "-"),
    ("minus-to-plus", r"(?<=\s)-(?=\s)", "+"),
    ("plus-assign-to-minus", r"(?<=\s)\+=(?=\s)", "-="),
    ("minus-assign-to-plus", r"(?<=\s)-=(?=\s)", "+="),
    ("times-to-plus", r"(?<=\s)\*(?=\s)", "+"),
    ("div-to-rem", r"(?<=\s)/(?=\s)", "%"),
    ("rem-to-div", r"(?<=\s)%(?=\s)", "/"),
    ("bitand-to-bitor", r"(?<=\s)&(?=\s)", "|"),
    ("bitor-to-bitand", r"(?<=\s)\|(?=\s)", "&"),
    ("xor-to-bitor", r"(?<=\s)\^(?=\s)", "|"),
    ("shl-to-shr", r"(?<=\s)<<(?=\s)", ">>"),
    ("shr-to-shl", r"(?<=\s)>>(?=\s)", "<<"),
    ("drop-not", r"!(?=[A-Za-z_(])", ""),
    ("true-to-false", r"\btrue\b", "false"),
    ("false-to-true", r"\bfalse\b", "true"),
    ("literal-plus-one", r"(?<![\w.])(\d+)(?![\w.])", None),  # n -> n + 1
]

SKIP_LINE = re.compile(r"^\s*(//|ensures|requires|always|ghost|#\[|#!\[|use |pub use |mod |impl Model)")


def code_lines(lines, only_fn=None):
    """Indices of the lines that may be changed: inside a function's body, not in a contract, a ghost
    block, a test module, or a comment. With `only_fn`, only in that function."""
    out = []
    in_tests = False
    depth = 0
    fn_name, fn_depth, in_body = None, None, False
    for i, line in enumerate(lines):
        stripped = line.strip()
        if re.match(r"#\[cfg\(test\)\]", stripped):
            in_tests = True
        m = re.match(r"(pub(\(crate\))? )?(const )?fn (\w+)", stripped)
        if m and not in_body:
            fn_name, fn_depth, in_body = m.group(4), depth, False
        opens, closes = line.count("{"), line.count("}")
        # The body starts at the first line that is only `{`, or that ends a signature with `{`
        # (but not a contract's braces, which close on the same line).
        if fn_name is not None and not in_body and (stripped == "{" or (stripped.endswith("{") and not SKIP_LINE.match(stripped) and m)):
            in_body = True
            depth += opens - closes
            continue
        depth += opens - closes
        if in_body and depth <= fn_depth:
            fn_name, in_body = None, False
            continue
        if in_tests or not in_body or SKIP_LINE.match(line) or "ghost" in line or not stripped:
            continue
        if only_fn and fn_name != only_fn:
            continue
        out.append(i)
    return out


def mutants_of(line):
    """Each (operator, new line) that one change to `line` makes."""
    code = line.split("//", 1)[0]
    out = []
    # A statement deleted: one that ends the line, and doesn't bind a name or return.
    stripped = code.strip()
    if stripped.endswith(";") and not re.match(r"(let|return|break|continue)\b", stripped) and stripped.count("(") == stripped.count(")"):
        out.append(("delete-statement", line[:len(line) - len(line.lstrip())] + "// " + stripped))
    for name, pattern, repl in OPERATORS:
        for m in re.finditer(pattern, code):
            if name == "literal-plus-one":
                new = str(int(m.group(1)) + 1)
            else:
                new = repl
            out.append((name, line[:m.start()] + new + line[m.end():]))
    return out


def all_mutants(lines, only_fn=None):
    return [(i, name, new) for i in code_lines(lines, only_fn) for name, new in mutants_of(lines[i])]


def read_known(path):
    """{(operator, changed line): why} from a known-survivors file. A malformed line, or an operator
    that this tool doesn't have, is an error that names the line."""
    known = {}
    names = {name for name, _, _ in OPERATORS} | {"delete-statement"}
    if path.exists():
        for n, line in enumerate(path.read_text().splitlines(), 1):
            if not line.strip() or line.lstrip().startswith("#"):
                continue
            parts = [part.strip() for part in line.split(" | ", 2)]
            if len(parts) != 3 or not all(parts):
                sys.exit(f"error: {path}:{n}: expected `operator | changed line | why`")
            name, new, why = parts
            if name not in names:
                sys.exit(f"error: {path}:{n}: no operator is named `{name}`")
            known[(name, new)] = why
    return known


def stale_known(known, lines):
    """The listed mutants that the source no longer makes, so that their entries can go."""
    made = {(name, new.strip()) for _, name, new in all_mutants(lines)}
    return sorted(k for k in known if k not in made)


def build(target, timeout, tests=()):
    """'killed' if the build fails or a test fails, 'survived' if both pass, 'timeout' if either takes
    too long."""
    for command in [["bazel", "build", target]] + ([["bazel", "test", *tests]] if tests else []):
        try:
            done = subprocess.run(command, cwd=ROOT, capture_output=True, text=True, timeout=timeout)
        except subprocess.TimeoutExpired:
            return "timeout"
        if done.returncode != 0:
            return "killed"
    return "survived"


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("target")
    ap.add_argument("source")
    ap.add_argument("--fn", dest="only_fn", help="only mutate this function")
    ap.add_argument("--count", type=int, default=30, help="how many mutants to build, at random")
    ap.add_argument("--all", action="store_true", help="build every mutant")
    ap.add_argument("--seed", type=int, default=1)
    ap.add_argument("--list", action="store_true", help="list the mutants, and build none")
    ap.add_argument("--timeout", type=int, default=600)
    ap.add_argument("--known", help="the known-survivors file (default tests/mutants/NAME.txt)")
    ap.add_argument("--test", action="append", default=[], metavar="TARGET",
                    help="a test target that must also pass, so a mutant that breaks behaviour is killed (repeatable)")
    ap.add_argument("--check-known", action="store_true",
                    help="check that each listed survivor is still a mutant of the source, and build nothing")
    args = ap.parse_args()
    known_path = pathlib.Path(args.known) if args.known else ROOT / "tests/mutants" / (args.target.rsplit(":", 1)[-1] + ".txt")
    known = read_known(known_path)

    path = pathlib.Path(args.source) if pathlib.Path(args.source).is_absolute() else ROOT / args.source
    original = path.read_text()
    lines = original.split("\n")
    mutants = all_mutants(lines, args.only_fn)
    if not args.all and len(mutants) > args.count:
        mutants = sorted(random.Random(args.seed).sample(mutants, args.count))
    if args.check_known:
        stale = stale_known(known, lines)
        for name, new in stale:
            print(f"  {known_path}: no longer a mutant of {args.source}: {name} | {new}")
        print(f"{len(known)} listed, {len(stale)} stale")
        return 1 if stale else 0
    if args.list:
        for i, name, new in mutants:
            print(f"{args.source}:{i + 1}: {name}: {new.strip()}")
        print(f"{len(mutants)} mutant(s)")
        return 0

    if build(args.target, args.timeout, args.test) != "survived":
        sys.exit(f"error: {args.target} doesn't build, or its tests don't pass, as it is")

    def restore(*_):
        path.write_text(original)
        sys.exit(130)

    signal.signal(signal.SIGINT, restore)
    signal.signal(signal.SIGTERM, restore)
    survivors, counts = [], {"killed": 0, "survived": 0, "equivalent": 0, "timeout": 0}
    stale = []
    try:
        for n, (i, name, new) in enumerate(mutants, 1):
            changed = lines[:i] + [new] + lines[i + 1:]
            path.write_text("\n".join(changed))
            verdict = build(args.target, args.timeout, args.test)
            listed = (name, new.strip()) in known
            if verdict == "survived" and listed:
                verdict = "equivalent"
            elif verdict == "killed" and listed:
                stale.append((i, name, new))
            counts[verdict] += 1
            print(f"[{n}/{len(mutants)}] {verdict:8} {args.source}:{i + 1}: {name}: {new.strip()}", flush=True)
            if verdict == "survived":
                survivors.append((i, name, new))
    finally:
        path.write_text(original)
    print(f"\n{counts['killed']} killed, {counts['survived']} survived, {counts['equivalent']} known to be equivalent, "
          f"{counts['timeout']} timed out")
    for i, name, new in survivors:
        print(f"  survived {args.source}:{i + 1}: {name}\n    was: {lines[i].strip()}\n    now: {new.strip()}")
    for i, name, new in stale:
        print(f"  listed in {known_path.relative_to(ROOT)} but killed now: {name} | {new.strip()}")
    return 1 if survivors or stale else 0


if __name__ == "__main__":
    sys.exit(main())
