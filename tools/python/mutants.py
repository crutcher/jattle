#!/usr/bin/env python3
"""Mutation testing for proofs: is each contract strong enough to refuse a wrong body?

    tools/python/mutants.py nat                        30 mutants at random, from every file of crates/math/nat/src
    tools/python/mutants.py nat --fn shr               only in `fn shr`
    tools/python/mutants.py expect --file run.rt       only in crates/rattle/expect/src/run.rt (repeatable)
    tools/python/mutants.py nat --all --list           list them all, and build none
    tools/python/mutants.py nat --check-known          check the known-survivors list, and build nothing
    tools/python/mutants.py --changed origin/main      presubmit's sample: a few mutants of each crate changed
    tools/python/mutants.py syntax_matchers --all      a library nested in another crate's directory (#1709)

It makes small changes to the crate's code, one at a time (a comparison, an operator, a negation, a
literal, a deleted statement), and checks each: `bazel build //crates/GROUP/NAME:NAME`, then the crate's tests
(every test target under crates/GROUP/NAME, its laws included; `--no-tests` skips them, and `--test TARGET`
adds others). A proved crate should refuse every one: a change that still proves and passes
("survives") shows a contract that says too little, or code whose result doesn't depend on it. Some
survivors are equivalent to the original, such as `i < n` for `i != n` in a loop that counts up to n;
read each one.

Contracts, ghost code, comments and tests are left alone: a `#[cfg(test)]` module, inline to its
closing brace or in a file of its own (lower's `lower_tests.rt`), the item after `#[test]` or
`#[cfg(test)]`, and files named tests.rt.
Each file is restored after each build, and on any exit. A build that runs past `--timeout` counts as
neither.

Survivors that mean the same as the original are listed, with the reason, in tests/mutants/NAME.txt,
one a line: `operator | the changed line | why`. An entry matches that change in any of the crate's
files. A listed survivor doesn't fail the run, and a listed mutant that is now killed is reported, so
that the list stays true.

`--changed BASE` is the full presubmit's sample (#117): the crates with a file changed since BASE's
merge base (under the crate's directory, or its known-survivors file), `--count` mutants of each (4 by
default here), seeded from the commit so that a rerun draws the same ones, one build at a time, and no
new mutant started past `--budget` seconds. A crate with no known-survivors file has no recorded run,
and is skipped with a note. It fails only on a survivor that the crate's file doesn't list; a listed
mutant that is killed now, or one that timed out, is a note. `tools/python/mutants.py NAME --count N
--seed S` reruns one crate's sample, with the N and S it printed.
"""

import argparse
import functools
import pathlib
import random
import re
import subprocess
import sys
import time

from plant import Planting, PlantError
from toolkit import ROOT
from crate_dirs import crate_dirs
from crate_dirs import crates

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
    block, a test, or a comment. A test is a `#[cfg(test)]` module, to its closing brace, or the item
    after `#[test]` or `#[cfg(test)]` (a function's body; other attributes may come between). With
    `only_fn`, only in that function."""
    out = []
    depth = 0
    tests_depth = None  # in a #[cfg(test)] module: the depth outside it
    pending = False  # a #[test] or #[cfg(test)] waits for its item
    fn_name, fn_depth, in_body, fn_test = None, None, False, False
    for i, line in enumerate(lines):
        stripped = line.strip()
        item_is_test = False
        if re.match(r"#\[(cfg\(test\)|test)\]", stripped):
            pending = True
        elif pending and stripped and not stripped.startswith(("#[", "//")):
            item_is_test, pending = True, False
        if item_is_test and tests_depth is None and re.match(r"(pub(\(crate\))? )?mod \w+", stripped) and not stripped.endswith(";"):
            tests_depth = depth
        m = re.match(r"(pub(\(crate\))? )?(const )?fn (\w+)", stripped)
        if m and not in_body:
            fn_name, fn_depth, in_body, fn_test = m.group(4), depth, False, item_is_test
        opens, closes = line.count("{"), line.count("}")
        # The body starts at the first line that is only `{`, or that ends a signature with `{`
        # (but not a contract's braces, which close on the same line).
        if fn_name is not None and not in_body and (stripped == "{" or (stripped.endswith("{") and not SKIP_LINE.match(stripped) and m)):
            in_body = True
            depth += opens - closes
            continue
        depth += opens - closes
        if tests_depth is not None and closes and depth <= tests_depth:
            tests_depth = None
            continue
        if in_body and depth <= fn_depth:
            fn_name, in_body, fn_test = None, False, False
            continue
        if tests_depth is not None or fn_test or not in_body or SKIP_LINE.match(line) or "ghost" in line or not stripped:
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
    """{(operator, changed line): why} from a known-survivors file. The operator ends at the first ` | `
    and the why starts after the last, so a changed line may hold ` | ` itself (Rattle's `a | b`) and a
    why may not. A malformed line, or an operator that this tool doesn't have, is an error that names
    the line."""
    known = {}
    names = {name for name, _, _ in OPERATORS} | {"delete-statement"}
    if path.exists():
        for n, line in enumerate(path.read_text().splitlines(), 1):
            if not line.strip() or line.lstrip().startswith("#"):
                continue
            head, _, rest = line.partition(" | ")
            parts = [part.strip() for part in [head, *rest.rsplit(" | ", 1)]] if rest else [line]
            if len(parts) != 3 or not all(parts):
                sys.exit(f"error: {path}:{n}: expected `operator | changed line | why`")
            name, new, why = parts
            if name not in names:
                sys.exit(f"error: {path}:{n}: no operator is named `{name}`")
            known[(name, new)] = why
    return known


def stale_known(known, files):
    """The listed mutants that no file of the crate makes any more, so that their entries can go.
    `files` is a list of each file's lines."""
    made = {(name, new.strip()) for lines in files for _, name, new in all_mutants(lines)}
    return sorted(k for k in known if k not in made)


TEST_MOD = re.compile(r"^\s*#\[cfg\(test\)\]\s*\n\s*(?:pub(?:\(crate\))? )?mod (\w+);", re.M)


def test_module_files(src, paths):
    """The files among `paths` that hold a test module declared in another file, `#[cfg(test)] mod
    NAME;` (lower's `lower_tests.rt`, eval's `builtins_tests.rt`): NAME.rt, or NAME/mod.rt and every file
    under NAME/, beside a lib.rt, main.rt or mod.rt, or under the directory of the file's own name.
    code_lines can't see their `#[cfg(test)]`, which is in the declaring file."""
    out = set()
    for p in paths:
        here = p.parent if p.name in ("lib.rt", "main.rt", "mod.rt") else p.parent / p.stem
        for name in TEST_MOD.findall(p.read_text()):
            out.add(here / f"{name}.rt")
            out |= {q for q in paths if here / name in q.parents}
    return out


def crate_sources(crate_dir, only_files=()):
    """The crate's source files that may be mutated: every .rt under src/ but tests.rt and a test
    module in a file of its own (test_module_files)."""
    src = crate_dir / "src"
    if only_files:
        return [src / f for f in only_files]
    paths = sorted(p for p in src.rglob("*.rt") if p.name != "tests.rt")
    tests = test_module_files(src, paths)
    return [p for p in paths if p not in tests]


def pick(mutants, count, seed):
    """`count` of `mutants` drawn with `seed`, in source order; all of them if there are no more."""
    if len(mutants) <= count:
        return list(mutants)
    return sorted(random.Random(seed).sample(mutants, count))


def commit_seed(commit):
    """A seed from a commit's hash: its first 8 hex digits, so that a sample is the same on each run of
    one commit, and moves to other mutants with the next."""
    return int(commit[:8], 16)


def known_path_of(name):
    return ROOT / "tests/mutants" / f"{name}.txt"


@functools.lru_cache(maxsize=None)
def library_dirs():
    """Every library this tool can run, name → directory: the top-level crates (crate_dirs), and a
    library nested in another's directory (#1709), such as `crates/verne/syntax/matchers`, by its
    target's name when no other package has that name and it isn't a top-level crate's."""
    tops = crate_dirs()
    top_dirs = {str(d) for d in tops.values()}
    nested = [(pathlib.PurePosixPath(str(pkg)), name) for pkg, name in crates() if str(pkg) not in top_dirs]
    counts = {}
    for _, name in nested:
        counts[name] = counts.get(name, 0) + 1
    out = dict(tops)
    for pkg, name in nested:
        if name not in tops and counts[name] == 1:
            out[name] = pkg
    return out


def library_of(arg, dirs):
    """The library NAME, or the one whose package is the path ARG: its name. An error names the choices."""
    arg = arg.rstrip("/")
    if arg in dirs:
        return arg
    for name, d in dirs.items():
        if str(d) == arg:
            return name
    sys.exit(f"error: no library named {arg}: give a crate's name (as in crates/GROUP/NAME), a nested library's "
             f"target name (syntax_matchers), or its package's path")


def sampled_dirs(dirs):
    """The libraries presubmit's sample maps a change to: every top-level crate, and a nested library
    once it has a recorded run (its known-survivors file). Before that, a change under it counts for
    the crate around it, as it did before #1709."""
    tops = crate_dirs()
    return {name: d for name, d in dirs.items() if name in tops or known_path_of(name).exists()}


def changed_crates(paths, dirs):
    """The libraries that `paths` (relative to the root) touch: a file under the library's directory
    (the innermost, for a nested one), or its known-survivors file. `dirs` is name → directory."""
    out = set()
    deepest = sorted(dirs.items(), key=lambda item: len(pathlib.PurePosixPath(str(item[1])).parts), reverse=True)
    for path in paths:
        p = pathlib.PurePosixPath(path)
        if p.parent == pathlib.PurePosixPath("tests/mutants") and p.suffix == ".txt" and p.stem in dirs:
            out.add(p.stem)
            continue
        for name, d in deepest:
            if pathlib.PurePosixPath(str(d)) in p.parents:
                out.add(name)
                break
    return sorted(out)


def changed_paths(base):
    """The files changed between BASE's merge base with HEAD and HEAD."""
    merge_base = subprocess.run(["git", "merge-base", base, "HEAD"], cwd=ROOT, capture_output=True, text=True, check=True).stdout.strip()
    done = subprocess.run(["git", "diff", "--name-only", merge_base, "HEAD"], cwd=ROOT, capture_output=True, text=True, check=True)
    return done.stdout.split()


def crate_path(name):
    """A library's directory relative to the root, as text."""
    return str(library_dirs()[name])


def label(name):
    """A library's target: `//crates/math/nat:nat`, `//crates/verne/syntax/matchers:syntax_matchers`."""
    return f"//{crate_path(name)}:{name}"


def crate_tests(name):
    """Every test target under the library's directory."""
    done = subprocess.run(["bazel", "query", f"tests(//{crate_path(name)}/...)"], cwd=ROOT, capture_output=True, text=True)
    return [t for t in done.stdout.split() if t.startswith("//")]


def build(target, timeout, tests=()):
    """'killed' if the build fails or a test fails, 'survived' if both pass, 'timeout' if either takes
    too long."""
    for command in [["bazel", "build", target]] + ([["bazel", "test", *tests]] if tests else []):
        try:
            # Only the exit status counts. Bytes, not text: a test may print bytes that aren't UTF-8
            # (syntax_matchers' do), which a text decode refused, ending the run.
            done = subprocess.run(command, cwd=ROOT, capture_output=True, timeout=timeout)
        except subprocess.TimeoutExpired:
            return "timeout"
        if done.returncode != 0:
            return "killed"
    return "survived"


class Run:
    """One crate's mutants, built one at a time: the verdicts, the survivors that its known-survivors
    file doesn't list, and the listed ones that are killed now."""

    def __init__(self, name, known_path, known):
        self.name, self.known_path, self.known = name, known_path, known
        self.counts = {"killed": 0, "survived": 0, "equivalent": 0, "timeout": 0}
        self.survivors, self.stale, self.timeouts = [], [], []
        self.not_run = 0


def classify(verdict, listed):
    """The verdict a build's outcome counts as: a listed survivor is 'equivalent'. Also whether a
    listed mutant is stale (killed now)."""
    if verdict == "survived" and listed:
        return "equivalent", False
    return verdict, verdict == "killed" and listed


def run_mutants(run, target, mutants, lines_of, rel, timeout, tests, deadline=None):
    """Build and test each mutant, restoring the files after each. With `deadline` (a time.monotonic()
    value), no mutant starts after it; those are counted in `run.not_run`. Returns False when the run
    was interrupted."""
    paths = sorted({p for p, _, _, _ in mutants})
    # plant.py's lock and backups (#713): one run at a time, the files backed up by full path and
    # compared with their backups byte for byte after each mutant, and restored on a signal, or by
    # `tools/python/plant.py --restore` after `kill -9`.
    try:
        planting = Planting(ROOT, [str(p) for p in paths])
        planting.__enter__()
    except PlantError as e:
        sys.exit(f"error: {e}")
    try:
        for n, (p, i, op, new) in enumerate(mutants, 1):
            if deadline is not None and time.monotonic() > deadline:
                run.not_run = len(mutants) - n + 1
                print(f"  the budget is spent: {run.not_run} of {run.name}'s mutants not built", flush=True)
                break
            lines = lines_of[p]
            p.write_text("\n".join(lines[:i] + [new] + lines[i + 1:]))
            try:
                verdict = build(target, timeout, tests)
            finally:
                planting.restore()
            verdict, stale = classify(verdict, (op, new.strip()) in run.known)
            if stale:
                run.stale.append((p, i, op, new))
            run.counts[verdict] += 1
            print(f"[{n}/{len(mutants)}] {verdict:8} {rel[p]}:{i + 1}: {op}: {new.strip()}", flush=True)
            if verdict == "survived":
                run.survivors.append((p, i, op, new))
            elif verdict == "timeout":
                run.timeouts.append((p, i, op, new))
    except KeyboardInterrupt:
        print("interrupted: the files are restored", file=sys.stderr)
        return False
    finally:
        planting.__exit__(None, None, None)
    return True


def report(run, lines_of, rel):
    c = run.counts
    print(f"\n{c['killed']} killed, {c['survived']} survived, {c['equivalent']} known to be equivalent, "
          f"{c['timeout']} timed out")
    for p, i, op, new in run.survivors:
        print(f"  survived {rel[p]}:{i + 1}: {op}\n    was: {lines_of[p][i].strip()}\n    now: {new.strip()}")
    for p, i, op, new in run.stale:
        print(f"  listed in {run.known_path.relative_to(ROOT)} but killed now: {op} | {new.strip()}")


def prepare(name, only_files=(), only_fn=None):
    """A crate's target, sources (their text, lines and relative names) and every mutant of them."""
    crate_dir = ROOT / crate_path(name)
    if not (crate_dir / "src").is_dir():
        sys.exit(f"error: {crate_path(name)}/src isn't a directory")
    paths = crate_sources(crate_dir, only_files)
    lines_of = {p: p.read_text().split("\n") for p in paths}
    rel = {p: str(p.relative_to(ROOT)) for p in paths}
    mutants = [(p, i, op, new) for p in paths for i, op, new in all_mutants(lines_of[p], only_fn)]
    return crate_dir, paths, lines_of, rel, mutants


def sample_changed(args):
    """Presubmit's sample (#117): a few mutants of each changed crate that has a recorded run."""
    seed = args.seed
    if seed is None:
        commit = subprocess.run(["git", "rev-parse", "HEAD"], cwd=ROOT, capture_output=True, text=True, check=True).stdout.strip()
        seed = commit_seed(commit)
    count = args.count if args.count is not None else 4
    names = changed_crates(changed_paths(args.changed), sampled_dirs(library_dirs()))
    if not names:
        print(f"no crate changed since {args.changed}")
        return 0
    started = time.monotonic()
    deadline = started + args.budget
    new, notes, sampled = [], [], 0
    for name in names:
        known_path = known_path_of(name)
        if not known_path.exists():
            notes.append(f"{name}: skipped, since it has no recorded run ({known_path.relative_to(ROOT)} doesn't exist): "
                         f"run `tools/python/mutants.py {name} --all` and list its equivalent survivors there to include it")
            continue
        if time.monotonic() > deadline:
            notes.append(f"{name}: skipped, since the budget ({args.budget} s) is spent")
            continue
        _, _, lines_of, rel, mutants = prepare(name)
        mutants = pick(mutants, count, seed)
        print(f"\n{name}: {len(mutants)} mutant(s), seed {seed} (rerun: tools/python/mutants.py {name} --count {count} --seed {seed})", flush=True)
        if not mutants:
            continue
        target = label(name)
        tests = ([] if args.no_tests else crate_tests(name)) + args.test
        if build(target, args.timeout, tests) != "survived":
            sys.exit(f"error: {target} doesn't build, or its tests don't pass, as it is")
        run = Run(name, known_path, read_known(known_path))
        sampled += 1
        if not run_mutants(run, target, mutants, lines_of, rel, args.timeout, tests, deadline):
            return 130
        report(run, lines_of, rel)
        if run.not_run:
            notes.append(f"{name}: {run.not_run} of its mutants not built, since the budget ({args.budget} s) is spent")
        new += [(run, m) for m in run.survivors]
        for p, i, op, line in run.stale:
            notes.append(f"{name}: listed in {known_path.relative_to(ROOT)} but killed now, so its line can go: {op} | {line.strip()}")
        for p, i, op, line in run.timeouts:
            notes.append(f"{name}: timed out after {args.timeout} s, so neither killed nor survived: {rel[p]}:{i + 1}: {op}")
    print(f"\n{len(names)} crate(s) changed since {args.changed}, {sampled} sampled, in {time.monotonic() - started:.0f} s")
    for note in notes:
        print(f"  note: {note}")
    if new:
        print(f"\n{len(new)} new survivor(s), not listed as equivalent:")
        for run, (p, i, op, line) in new:
            print(f"  {run.name}: {p.relative_to(ROOT)}:{i + 1}: {op}: {line.strip()}\n    would be listed as: {op} | {line.strip()} | WHY")
        print("A survivor means the contract or the tests don't refuse that change. Either strengthen the contract, "
              "or add a test that kills it; or, if it means the same as the original, add a line "
              "`operator | the changed line | why` to the crate's tests/mutants/NAME.txt.")
        return 1
    return 0


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("crate", nargs="?", help="the crate's name, as in crates/GROUP/NAME")
    ap.add_argument("--changed", metavar="BASE",
                    help="sample the crates changed since BASE's merge base, in place of one crate (presubmit)")
    ap.add_argument("--budget", type=int, default=900,
                    help="with --changed: start no mutant after this many seconds (default 900)")
    ap.add_argument("--file", action="append", default=[], metavar="FILE",
                    help="only mutate this file of the crate's src/ (repeatable)")
    ap.add_argument("--fn", dest="only_fn", help="only mutate this function")
    ap.add_argument("--count", type=int, help="how many mutants to build, at random (default 30; 4 each with --changed)")
    ap.add_argument("--all", action="store_true", help="build every mutant")
    ap.add_argument("--seed", type=int, help="the sample's seed (default 1; with --changed, from the commit)")
    ap.add_argument("--list", action="store_true", help="list the mutants, and build none")
    ap.add_argument("--timeout", type=int, default=600)
    ap.add_argument("--known", help="the known-survivors file (default tests/mutants/NAME.txt)")
    ap.add_argument("--no-tests", action="store_true", help="only build; don't run the crate's tests")
    ap.add_argument("--test", action="append", default=[], metavar="TARGET",
                    help="another test target that must also pass (repeatable)")
    ap.add_argument("--check-known", action="store_true",
                    help="check that each listed survivor is still a mutant of the crate, and build nothing")
    args = ap.parse_args()
    if args.changed:
        if args.crate or args.file or args.only_fn or args.all or args.list or args.known or args.check_known:
            ap.error("--changed takes no crate, and only --count, --seed, --budget, --timeout, --no-tests and --test")
        return sample_changed(args)
    if not args.crate:
        ap.error("give a crate, or --changed BASE")
    name = library_of(args.crate, library_dirs())
    crate_dir, paths, lines_of, rel, mutants = prepare(name, args.file, args.only_fn)
    target = label(name)
    known_path = pathlib.Path(args.known) if args.known else known_path_of(name)
    known = read_known(known_path)
    if not args.all:
        mutants = pick(mutants, args.count if args.count is not None else 30, args.seed if args.seed is not None else 1)
    if args.check_known:
        stale = stale_known(known, [p.read_text().split("\n") for p in crate_sources(crate_dir)] if args.file else list(lines_of.values()))
        for op, new in stale:
            print(f"  {known_path}: no longer a mutant of {crate_path(name)}: {op} | {new}")
        print(f"{len(known)} listed, {len(stale)} stale")
        return 1 if stale else 0
    if args.list:
        for p, i, op, new in mutants:
            print(f"{rel[p]}:{i + 1}: {op}: {new.strip()}")
        print(f"{len(mutants)} mutant(s)")
        return 0

    tests = ([] if args.no_tests else crate_tests(name)) + args.test
    if build(target, args.timeout, tests) != "survived":
        sys.exit(f"error: {target} doesn't build, or its tests don't pass, as it is")
    run = Run(name, known_path, known)
    if not run_mutants(run, target, mutants, lines_of, rel, args.timeout, tests):
        return 130
    report(run, lines_of, rel)
    return 1 if run.survivors or run.stale else 0


if __name__ == "__main__":
    sys.exit(main())
