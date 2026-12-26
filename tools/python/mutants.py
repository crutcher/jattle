#!/usr/bin/env python3
"""Mutation testing for proofs: is each contract strong enough to refuse a wrong body?

    tools/python/mutants.py nat                        30 mutants at random, from every file of crates/math/nat/src
    tools/python/mutants.py nat --fn shr               only in `fn shr`
    tools/python/mutants.py expect --file run.rt       only in crates/rattle/expect/src/run.rt (repeatable)
    tools/python/mutants.py nat --all --list           list them all, and build none
    tools/python/mutants.py nat --check-known          check the known-survivors list, and build nothing
    tools/python/mutants.py lexer --file token.rt --all --record   record one file's run (#1710)
    tools/python/mutants.py lexer --coverage           which files have a current record, and build nothing
    tools/python/mutants.py --changed origin/main      presubmit's sample: a few mutants of each crate changed
    tools/python/mutants.py --rates                    each crate's kill rate over presubmit's samples here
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

A big crate, whose whole run takes days, is recorded a file at a time instead (#1710): src/FILE.rt's
record is tests/mutants/NAME/FILE.txt, in the same form, and its entries match only in that file. Each
starts with a stamp, `# ran at COMMIT (file BLOB): N mutants, K killed, S survived, T timed out`, which
`--all --record` writes from a whole run of the file at a commit that has it as it is. The file's git
blob says whether it has changed since, even once a squash merge drops the commit: `--coverage` shows
each file's record as current, stale or missing. `--record` keeps the whys of the survivors still
listed, drops the entries killed now, and writes each new survivor with the why UNREAD, which
`--check-known` (and so presubmit) refuses until someone reads it. A crate keeps one kind of record.

`--changed BASE` is the full presubmit's sample (#117): the crates with a file the head itself changes
against BASE (under the crate's directory, or its known-survivors file): a file that differs between
BASE's tree and the head's and also changed since their merge base, so that layers `main` has
squash-merged since, or files `main` gained since, are not the head's (#2014). `--count` mutants of each (4 by
default here), seeded from the commit so that a rerun draws the same ones, one build at a time, and no
new mutant started past `--budget` seconds of the sample. It fails only on a survivor that the crate's file doesn't
list, and that `main` doesn't have too (a survivor in a file the head leaves as it is, when nothing else
the head changes in the crate is a spec, a record, a BUILD file or a test, is `main`'s: it is reported,
to be filed or recorded, and doesn't fail). A listed mutant that is killed now, or one that timed out,
is a note. Then each changed crate with no record for every file (records per file, or none yet;
#1710): `--rate-count` mutants (2) drawn from the whole crate, reported as a kill rate. Of those, only
a survivor in a file whose current record doesn't list it fails; one in a file with no current record
is counted in the rate and noted. Each crate's sample, with the seconds its mutants took, is appended
to build/mutants/rates.tsv, and `--rates` sums each crate's over every run there.
The crates take turns (#2502): every crate's first mutant, then every crate's second, and so on (those
with a record first, then the others in an order the seed draws), so a budget that ends part way leaves
no changed crate unsampled while another has two. A crate's first mutant is bound only by `--budget`;
a kill-rate crate's later ones, also by `--rate-budget` seconds (180) of the sample.
Before the budget starts, every crate to be sampled is built and tested as it is, warm, in one Bazel
command each with its output shown, so a crate that is broken fails with its real error (#2366). A
crate whose sample the budget leaves with no mutant built is a `warning: mutant sample:` line,
which `merge_queue.ts presubmit wait` repeats under a PASS.
`tools/python/mutants.py NAME --count N --seed S` reruns one crate's sample, with the N and S it printed.
"""

import argparse
import functools
import hashlib
import pathlib
import random
import re
import subprocess
import sys
import time
import typing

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


# The why that `--record` writes for a survivor nobody has read yet. read_known refuses it, so a record
# can't be merged until each one is read.
UNREAD = "UNREAD"


def read_known(path, unread_ok=False):
    """{(operator, changed line): why} from a known-survivors file. The operator ends at the first ` | `
    and the why starts after the last, so a changed line may hold ` | ` itself (Rattle's `a | b`) and a
    why may not. A malformed line, or an operator that this tool doesn't have, is an error that names
    the line; so is a why still UNREAD, unless `unread_ok` (a per-file record, which --check-known
    refuses instead, so that a run can still read it)."""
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
            if why == UNREAD and not unread_ok:
                sys.exit(f"error: {path}:{n}: a survivor that `--record` wrote is still {UNREAD}: read it, then kill it "
                         f"(a stronger contract, or a test) or say why it means the same as the original")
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
    """A crate's one record for every file: tests/mutants/NAME.txt."""
    return ROOT / "tests/mutants" / f"{name}.txt"


def records_dir_of(name):
    """A crate's records one per source file (#1710): tests/mutants/NAME/, a FILE.txt for src/FILE.rt."""
    return ROOT / "tests/mutants" / name


def has_records(name):
    """Whether the crate has a recorded run: one record for every file, or a record of at least one."""
    return known_path_of(name).exists() or records_dir_of(name).is_dir()


# A per-file record's stamp: the commit it ran at, the file's git blob hash then, and what the run found.
# The blob says whether the file has changed since, even once the commit is squashed away.
STAMP = re.compile(r"^# ran at ([0-9a-f]{40}) \(file ([0-9a-f]{40})\): (\d+) mutants, (\d+) killed, "
                   r"(\d+) survived, (\d+) timed out$")
COUNTS = ["mutants", "killed", "survived", "timeout"]


def stamp_line(commit, blob, counts):
    """A record's stamp. `survived` counts every survivor, listed or not: the record lists them."""
    return (f"# ran at {commit} (file {blob}): {counts['mutants']} mutants, {counts['killed']} killed, "
            f"{counts['survived']} survived, {counts['timeout']} timed out")


def read_stamp(path):
    """A record's stamp, {commit, blob, mutants, killed, survived, timeout}, or None if it has none."""
    for line in path.read_text().splitlines():
        m = STAMP.match(line)
        if m:
            return dict(zip(["commit", "blob"], m.groups()[:2]), **dict(zip(COUNTS, map(int, m.groups()[2:]))))
    return None


def blob_of(path):
    """The file's git blob hash, as `git hash-object` gives it."""
    data = path.read_bytes()
    return hashlib.sha1(b"blob %d\0" % len(data) + data).hexdigest()


def record_path_of(name, crate_dir, source):
    """The record of one source file: src/lex/num.rt's is tests/mutants/NAME/lex/num.txt."""
    return records_dir_of(name) / source.relative_to(crate_dir / "src").with_suffix(".txt")


class Known:
    """A crate's known survivors. One record for every file (tests/mutants/NAME.txt, or `--known`), whose
    entries match in any file; or records one per source file (tests/mutants/NAME/FILE.txt, #1710), whose
    entries match only in their file, and which a file without one doesn't have."""

    def __init__(self, whole_path=None, whole=None, records=None):
        self.whole_path, self.whole = whole_path, whole
        self.records = records or {}  # source path → (record path, entries)

    @classmethod
    def load(cls, name, crate_dir, known=None):
        """The crate's records; with `known`, that file as the one record for every file. A crate with
        both kinds is an error: one truth a crate."""
        if known is not None:
            return cls(known, read_known(known))
        whole, files = known_path_of(name), records_dir_of(name)
        if whole.exists() and files.is_dir():
            sys.exit(f"error: {name} has both {whole.relative_to(ROOT)} and {files.relative_to(ROOT)}/: keep one")
        if whole.exists():
            return cls(whole, read_known(whole))
        if not files.is_dir():
            return cls()  # no recorded run
        records = {}
        for path in sorted(files.rglob("*.txt")):
            source = crate_dir / "src" / path.relative_to(files).with_suffix(".rt")
            records[source] = (path, read_known(path, unread_ok=True))
        return cls(records=records)

    def lists(self, source, op, new):
        """Whether the mutant (op, changed line, stripped) of `source` is listed as equivalent."""
        if self.whole is not None:
            return (op, new) in self.whole
        return (op, new) in self.records.get(source, (None, {}))[1]

    def path_for(self, source):
        """The record that lists, or would list, a mutant of `source`."""
        return self.whole_path if self.whole is not None else self.records.get(source, (None,))[0]

    def __len__(self):
        if self.whole is not None:
            return len(self.whole)
        return sum(len(entries) for _, entries in self.records.values())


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
    once it has a recorded run (its known-survivors file, or a per-file record). Before that, a change under it counts for
    the crate around it, as it did before #1709."""
    tops = crate_dirs()
    return {name: d for name, d in dirs.items() if name in tops or has_records(name)}


def changed_crates(paths, dirs):
    """The libraries that `paths` (relative to the root) touch: a file under the library's directory
    (the innermost, for a nested one), or its known-survivors file or a per-file record of it. `dirs` is
    name → directory."""
    out = set()
    deepest = sorted(dirs.items(), key=lambda item: len(pathlib.PurePosixPath(str(item[1])).parts), reverse=True)
    for path in paths:
        p = pathlib.PurePosixPath(path)
        if p.parent == pathlib.PurePosixPath("tests/mutants") and p.suffix == ".txt" and p.stem in dirs:
            out.add(p.stem)
            continue
        if len(p.parts) > 3 and p.parts[:2] == ("tests", "mutants") and p.parts[2] in dirs:
            out.add(p.parts[2])
            continue
        for name, d in deepest:
            if pathlib.PurePosixPath(str(d)) in p.parents:
                out.add(name)
                break
    return sorted(out)


def changed_paths(base, head="HEAD"):
    """The files HEAD itself changes against BASE (#2014): those that differ between BASE's tree and
    HEAD's (two dots) and also changed since their merge base. Either diff alone is wrong somewhere.
    Since the merge base, a head built on layers that `main` has since squash-merged counts all of them
    as its own (B30 and B31 sampled `bigint`, which neither touched). Two dots alone, a head behind
    `main` counts every file `main` gained since as its own. Under a rebase the two agree.
    presubmit.sh's `--smoke` computes the same set in shell."""
    def names(*revs):
        done = subprocess.run(["git", "diff", "--no-renames", "--name-only", *revs], cwd=ROOT, capture_output=True,
                              text=True, check=True)
        return set(done.stdout.split())
    merge_base = subprocess.run(["git", "merge-base", base, head], cwd=ROOT, capture_output=True, text=True, check=True).stdout.strip()
    return sorted(names(merge_base, head) & names(base, head))


def blames_the_head(path, text_of):
    """Whether HEAD's change to `path`, a file of the crate being sampled, can let a mutant elsewhere in
    the crate survive: a spec (what a contract means), a known-survivors record, a BUILD file (which
    tests run), or a file with tests in it, on either side. `text_of(path)` is the file's text on each
    side, as a pair; a side that has no such file is None. A change elsewhere (a proof, a lemma, another
    function's body) can't weaken the contract around the mutant."""
    p = pathlib.PurePosixPath(path)
    if "specs" in p.parts or p.parts[:2] == ("tests", "mutants") or p.name in ("BUILD.bazel", "BUILD"):
        return True
    if "test" in p.name:
        return True
    return any(t is not None and ("#[test]" in t or "cfg(test)" in t) for t in text_of(path))


def mains_survivor(survivor_path, crate_changed, text_of):
    """Whether a survivor is `main`'s too, not HEAD's (#2014): its file is the same on both sides, and
    nothing else HEAD changes in the crate (`crate_changed`, paths relative to the root) blames it.
    `main` then makes the same mutant, under the same contract and tests, so it survives there too."""
    return survivor_path not in crate_changed and not any(blames_the_head(f, text_of) for f in crate_changed)


def text_at(rev, path):
    """A file's text at a git revision, or None if it has none there."""
    done = subprocess.run(["git", "show", f"{rev}:{path}"], cwd=ROOT, capture_output=True)
    return done.stdout.decode("utf-8", "replace") if done.returncode == 0 else None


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


def warm(targets, tests):
    """Build `targets` and run `tests` as they are, in one `bazel build` and one `bazel test`, with Bazel's
    output shown: the sample's baseline (#2366). A crate that is broken as it is fails here with the
    compiler's error, in place of a bare "doesn't build" from `build`, which keeps only the exit status.
    Returns the command that failed, or None."""
    for command in [["bazel", "build", *targets]] + ([["bazel", "test", *tests]] if tests else []):
        print(f"$ {' '.join(command)}", flush=True)
        if subprocess.run(command, cwd=ROOT).returncode != 0:
            return command
    return None


class Run:
    """One crate's mutants, built one at a time: the verdicts, the survivors that its known-survivors
    file doesn't list, and the listed ones that are killed now."""

    def __init__(self, name, known):
        self.name, self.known = name, known
        self.counts = {"killed": 0, "survived": 0, "equivalent": 0, "timeout": 0}
        self.survivors, self.stale, self.timeouts = [], [], []
        self.not_run = 0
        self.seconds = 0.0  # spent building and testing its mutants
        self.verdicts = []  # (path, line index, operator, new line, verdict), each mutant built


def classify(verdict, listed):
    """The verdict a build's outcome counts as: a listed survivor is 'equivalent'. Also whether a
    listed mutant is stale (killed now)."""
    if verdict == "survived" and listed:
        return "equivalent", False
    return verdict, verdict == "killed" and listed


class Job(typing.NamedTuple):
    """One mutant to build, for `run_jobs`: the crate's `Run`, target and tests, its sources' lines and
    relative names, the mutant `(path, line index, operator, new line)`, the time.monotonic() value
    past which it isn't started (None: no limit), and the tag its line is printed with."""
    run: "Run"
    target: str
    tests: list
    lines_of: dict
    rel: dict
    mutant: tuple
    limit: typing.Optional[float]
    tag: str


def run_jobs(jobs, timeout):
    """Build and test each job's mutant, in order, restoring the files after each. A job past its
    `limit` isn't started; it is counted in its run's `not_run`, and the first such of a crate is
    printed. Returns False when the run was interrupted."""
    paths = sorted({job.mutant[0] for job in jobs})
    # plant.py's lock and backups (#713): one run at a time, the files backed up by full path and
    # compared with their backups byte for byte after each mutant, and restored on a signal, or by
    # `tools/python/plant.py --restore` after `kill -9`.
    try:
        planting = Planting(ROOT, [str(p) for p in paths])
        planting.__enter__()
    except PlantError as e:
        sys.exit(f"error: {e}")
    try:
        for job in jobs:
            run, (p, i, op, new) = job.run, job.mutant
            if job.limit is not None and time.monotonic() > job.limit:
                if not run.not_run:
                    print(f"  the budget is spent: {run.name}'s mutants from here on not built", flush=True)
                run.not_run += 1
                continue
            lines = job.lines_of[p]
            p.write_text("\n".join(lines[:i] + [new] + lines[i + 1:]))
            began = time.monotonic()
            try:
                verdict = build(job.target, timeout, job.tests)
            finally:
                planting.restore()
            run.seconds += time.monotonic() - began
            verdict, stale = classify(verdict, run.known.lists(p, op, new.strip()))
            run.verdicts.append((p, i, op, new, verdict))
            if stale:
                run.stale.append((p, i, op, new))
            run.counts[verdict] += 1
            print(f"{job.tag} {verdict:8} {job.rel[p]}:{i + 1}: {op}: {new.strip()}", flush=True)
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


def run_mutants(run, target, mutants, lines_of, rel, timeout, tests):
    """One crate's mutants, built and tested one at a time (`run_jobs`), with no time limit. Returns
    False when the run was interrupted."""
    return run_jobs([Job(run, target, tests, lines_of, rel, m, None, f"[{n}/{len(mutants)}]")
                     for n, m in enumerate(mutants, 1)], timeout)


def round_robin(draws):
    """Each crate's drawn mutants in turns (#2502): every crate's first, then every crate's second, and
    so on. `draws` is [(key, [mutant, ...])] in the crates' order; returns [(key, k, mutant)], with k
    the mutant's place in its crate's draw, from 0. A budget that ends part way through then leaves no
    crate with none while another has two: in turn, B67 to B69 skipped eval, lower, syntax and cli,
    the crates whose mutants take longest, which the seed had drawn after the others."""
    rounds = max((len(ms) for _, ms in draws), default=0)
    return [(key, k, ms[k]) for k in range(rounds) for key, ms in draws if k < len(ms)]


def report(run, lines_of, rel, who=""):
    c = run.counts
    print(f"\n{who}{c['killed']} killed, {c['survived']} survived, {c['equivalent']} known to be equivalent, "
          f"{c['timeout']} timed out")
    for p, i, op, new in run.survivors:
        print(f"  survived {rel[p]}:{i + 1}: {op}\n    was: {lines_of[p][i].strip()}\n    now: {new.strip()}")
    for p, i, op, new in run.stale:
        print(f"  listed in {run.known.path_for(p).relative_to(ROOT)} but killed now: {op} | {new.strip()}")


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


RATES = "build/mutants/rates.tsv"
# `seconds` (#2502), the time its mutants took to build and test, is missing from rows written before it.
RATE_FIELDS = ["date", "commit", "crate", "kind", "seed", "sampled", "killed", "survived", "uncovered", "timeout",
               "seconds"]


def head_commit():
    return subprocess.run(["git", "rev-parse", "HEAD"], cwd=ROOT, capture_output=True, text=True, check=True).stdout.strip()


def current_record(known, source):
    """Whether `source` has a per-file record stamped with the file as it is."""
    path = known.records.get(source, (None,))[0]
    stamp = read_stamp(path) if path else None
    return stamp is not None and stamp["blob"] == blob_of(source)


def log_rate(row):
    """Append one crate's sample to build/mutants/rates.tsv (git-ignored), the kill rates' history."""
    path = ROOT / RATES
    path.parent.mkdir(parents=True, exist_ok=True)
    new = not path.exists()
    with path.open("a") as f:
        if new:
            f.write("\t".join(RATE_FIELDS) + "\n")
        f.write("\t".join(str(row[k]) for k in RATE_FIELDS) + "\n")


def rates_summary(path):
    """Each crate's kill rate over every sample in the log: (crate, samples, sampled, killed, last date,
    seconds a mutant). The last is the mean over the rows that time their mutants (#2502), or None."""
    totals = {}
    if path.exists():
        lines = path.read_text().splitlines()
        for line in lines[1:]:
            row = dict(zip(RATE_FIELDS, line.split("\t")))
            t = totals.setdefault(row["crate"], [0, 0, 0, "", 0, 0])
            t[0] += 1
            t[1] += int(row["sampled"])
            t[2] += int(row["killed"])
            t[3] = max(t[3], row["date"])
            if row.get("seconds"):
                t[4] += int(row["sampled"])
                t[5] += int(row["seconds"])
    return [(crate, *t[:4], t[5] / t[4] if t[4] else None) for crate, t in sorted(totals.items())]


# Each line of the sample that this starts, `merge_queue.ts presubmit wait` repeats under a PASS (#2366).
WARNING = "warning: mutant sample: "


def sample_changed(args):
    """Presubmit's sample (#117, #1710). Each changed crate with one record for every file (NAME.txt):
    `--count` mutants, and a survivor its record doesn't list fails. Then each changed crate without
    one (records per file, or none yet), in an order drawn with the seed: `--rate-count` mutants drawn
    from the whole crate, reported as a kill rate. There, only a survivor in a file whose current record
    doesn't list it fails; one in a file with no current record is counted, and noted. Every crate's
    sample is appended to build/mutants/rates.tsv."""
    commit = head_commit()
    seed = args.seed if args.seed is not None else commit_seed(commit)
    count = args.count if args.count is not None else 4
    dirs = sampled_dirs(library_dirs())
    paths = changed_paths(args.changed)
    names = changed_crates(paths, dirs)
    crate_changed = {name: {f for f in paths if changed_crates([f], dirs) == [name]} for name in names}
    sides = functools.lru_cache(maxsize=None)(lambda path: (text_at(args.changed, path), text_at("HEAD", path)))
    if not names:
        print(f"no crate changed since {args.changed}")
        return 0
    gated = [n for n in names if known_path_of(n).exists()]
    rated = [n for n in names if n not in gated]
    random.Random(seed).shuffle(rated)
    new, mains, notes, sampled, rates = [], [], [], 0, []
    # Loud, not a failure (#2366): a crate the budget skips, or a sample that built none, is a line that
    # `merge_queue.ts presubmit wait` repeats under PASS, so the lane posts it with the batch. Failing
    # would bounce a batch for its size, not its code, and a rerun meets the same budget.
    warnings = []
    plan = []  # (name, whole, mutants drawn, the crate's sources), in the order they are sampled
    for name in gated + rated:
        whole = name in gated
        if not whole and args.rate_count <= 0:
            notes.append(f"{name}: skipped, since it has no record for every file and --rate-count is 0")
            continue
        n_draw = count if whole else args.rate_count
        crate_dir, _, lines_of, rel, mutants = prepare(name)
        plan.append((name, whole, n_draw, pick(mutants, n_draw, seed), crate_dir, lines_of, rel))
    # The baseline, warm and before the budget starts (#2366): every crate to be sampled, built and
    # tested as it is, in one Bazel command each, its output shown. Charged to the budget one crate at a
    # time, cold since the sample runs first (#2014), it spent the whole of B60's: of 6 changed crates, 3
    # were sampled, and those built 0 mutants.
    tests_of = {name: ([] if args.no_tests else crate_tests(name)) + args.test for name, _, _, drawn, *_ in plan if drawn}
    if tests_of:
        print(f"\nThe {len(tests_of)} crate(s) to sample, built and tested as they are, before the budget starts:", flush=True)
        failed = warm([label(n) for n in tests_of], sorted({t for ts in tests_of.values() for t in ts}))
        if failed:
            sys.exit(f"error: `{' '.join(failed)}` fails before any mutant is made: a crate to sample doesn't build, or "
                     "its tests don't pass, as it is (Bazel's output is above)")
    # One queue for every crate, in turns (#2502): each crate's first mutant, then each one's second, and
    # so on. Run a crate at a time, the first crates drawn spent the budget, and lower, eval, syntax and
    # cli, whose mutants take a minute or two each, were skipped in B67, B68 and B69. A crate's first
    # mutant is bound only by --budget, so every changed crate is sampled unless that is spent; a
    # kill-rate crate's later ones, also by --rate-budget, both from the start of the sample.
    started = time.monotonic()
    deadline = started + args.budget
    rate_deadline = min(deadline, started + args.rate_budget)
    runs, draws = {}, []
    print(f"\nThe sample, a mutant of each crate in turn, seed {seed}:", flush=True)
    for name, whole, n_draw, mutants, crate_dir, lines_of, rel in plan:
        print(f"  {name}: {len(mutants)} mutant(s){'' if whole else ' of the whole crate, for a kill rate'} "
              f"(rerun: tools/python/mutants.py {name} --count {n_draw} --seed {seed})", flush=True)
        if mutants:
            runs[name] = Run(name, Known.load(name, crate_dir))
            draws.append((name, mutants))
    entry = {name: (whole, lines_of, rel) for name, whole, _, _, _, lines_of, rel in plan}
    turns, jobs = round_robin(draws), []
    for n, (name, k, mutant) in enumerate(turns, 1):
        whole, lines_of, rel = entry[name]
        limit = deadline if whole or k == 0 else rate_deadline
        jobs.append(Job(runs[name], label(name), tests_of[name], lines_of, rel, mutant, limit, f"[{n}/{len(turns)}] {name}:"))
    if not run_jobs(jobs, args.timeout):
        return 130
    for name, whole, n_draw, mutants, crate_dir, lines_of, rel in plan:
        if name not in runs:
            continue
        run, known = runs[name], runs[name].known
        kind = "whole" if whole else ("files" if records_dir_of(name).is_dir() else "none")
        if not run.verdicts:
            warnings.append(f"{name}: none of its {run.not_run} mutant(s) built, since the budget is spent")
            continue
        sampled += 1
        report(run, lines_of, rel, f"{name}: ")
        if run.not_run:
            notes.append(f"{name}: {run.not_run} of its mutants not built, since the budget is spent")
        # A crate with one record fails on every unlisted survivor; another, only on one in a file
        # whose record is current.
        failing = [m for m in run.survivors if whole or current_record(known, m[0])]
        uncovered = [m for m in run.survivors if m not in failing]
        # A survivor `main` has too isn't this head's to fix: it is reported, for the merge coordinator
        # to file or record, and doesn't fail the run (#2014).
        theirs = [m for m in failing
                  if mains_survivor(str(m[0].relative_to(ROOT)), crate_changed[name], sides)]
        new += [(run, m) for m in failing if m not in theirs]
        mains += [(run, m) for m in theirs]
        built = len(run.verdicts)
        c = run.counts
        row = {"date": time.strftime("%Y-%m-%dT%H:%M:%S"), "commit": commit[:12], "crate": name, "kind": kind,
               "seed": seed, "sampled": built, "killed": c["killed"], "survived": c["survived"] + c["equivalent"],
               "uncovered": len(uncovered), "timeout": c["timeout"], "seconds": round(run.seconds)}
        rates.append(row)
        if not args.no_log:
            log_rate(row)
        for p, i, op, line in uncovered:
            notes.append(f"{name}: survived in a file with no current record, so counted in the rate and not failed: "
                         f"{rel[p]}:{i + 1}: {op}: {line.strip()}")
        for p, i, op, line in run.stale:
            notes.append(f"{name}: listed in {known.path_for(p).relative_to(ROOT)} but killed now, so its line can go: {op} | {line.strip()}")
        for p, i, op, line in run.timeouts:
            notes.append(f"{name}: timed out after {args.timeout} s, so neither killed nor survived: {rel[p]}:{i + 1}: {op}")
    print(f"\n{len(names)} crate(s) changed since {args.changed}, {sampled} sampled, in {time.monotonic() - started:.0f} s")
    for row in rates:
        rate = f"{100 * row['killed'] / row['sampled']:.0f}%" if row["sampled"] else "none built"
        print(f"  kill rate: {row['crate']}: {row['killed']} of {row['sampled']} killed ({rate})"
              + ("" if row["kind"] == "whole" else f", from the whole crate ({'per-file records' if row['kind'] == 'files' else 'no record yet'})"))
    for note in notes:
        print(f"  note: {note}")
    for warning in warnings:
        print(f"{WARNING}{warning}")
    if mains:
        print(f"\n{len(mains)} survivor(s) that {args.changed} has too, in a file this head doesn't change, so not "
              "failed; file each, or record it:")
        for run, (p, i, op, line) in mains:
            where = run.known.path_for(p) or record_path_of(run.name, ROOT / crate_path(run.name), p)
            print(f"  {run.name}: {p.relative_to(ROOT)}:{i + 1}: {op}: {line.strip()}\n    would be listed in "
                  f"{where.relative_to(ROOT)} as: {op} | {line.strip()} | WHY")
    if new:
        print(f"\n{len(new)} new survivor(s), not listed as equivalent:")
        for run, (p, i, op, line) in new:
            where = run.known.path_for(p) or record_path_of(run.name, ROOT / crate_path(run.name), p)
            print(f"  {run.name}: {p.relative_to(ROOT)}:{i + 1}: {op}: {line.strip()}\n    would be listed in "
                  f"{where.relative_to(ROOT)} as: {op} | {line.strip()} | WHY")
        print("A survivor means the contract or the tests don't refuse that change. Either strengthen the contract, "
              "or add a test that kills it; or, if it means the same as the original, add a line "
              "`operator | the changed line | why` to the crate's record.")
        return 1
    return 0


def git(*args):
    return subprocess.run(["git", *args], cwd=ROOT, capture_output=True, text=True, check=True).stdout


def record_problem(name, args, known, paths):
    """Why `--record` can't run as asked, or None. A record must be a whole run of each file, of the text
    that the commit it is stamped with has."""
    if not args.all or args.only_fn or args.count is not None:
        return "--record takes --all, and neither --fn nor --count: a record is every mutant of each file"
    if args.known or known.whole is not None:
        return (f"--record writes per-file records, and {name} has one record for every file "
                f"({(known.whole_path or known_path_of(name)).relative_to(ROOT)}): keep one kind")
    changed = git("status", "--porcelain", "--", *[str(p) for p in paths]).strip()
    if changed:
        return f"--record stamps the commit, but these files differ from it; commit them first:\n{changed}"
    return None


def entry_key(line):
    """A record's entry line's (operator, changed line), or None for a comment or a blank."""
    if not line.strip() or line.lstrip().startswith("#"):
        return None
    head, _, rest = line.partition(" | ")
    return head.strip(), rest.rsplit(" | ", 1)[0].strip()


def record(name, crate_dir, run, paths, lines_of):
    """Write each file's record from a whole run of it: the stamp (commit, the file's blob, the counts),
    the entries it had that are still survivors, and each new survivor with the why UNREAD. Returns 1 if
    any survivor is unread, so that the run isn't taken as done."""
    commit = git("rev-parse", "HEAD").strip()
    unread = 0
    for p in paths:
        verdicts = [(op, new.strip(), v) for q, _, op, new, v in run.verdicts if q == p]
        counts = {"mutants": len(verdicts), "killed": sum(v == "killed" for *_, v in verdicts),
                  "survived": sum(v in ("survived", "equivalent") for *_, v in verdicts),
                  "timeout": sum(v == "timeout" for *_, v in verdicts)}
        survivors = [(op, new) for op, new, v in verdicts if v in ("survived", "equivalent")]
        path = record_path_of(name, crate_dir, p)
        old = path.read_text().splitlines() if path.exists() else [
            f"# Mutants of {p.relative_to(ROOT)} that survive because they mean the same as the original "
            f"(tools/python/mutants.py, #1710).",
            "# Each line: operator | the changed line, as the mutant has it | why it is the same."]
        comments = [line for line in old if entry_key(line) is None and line.strip() and not STAMP.match(line)]
        kept = [line for line in old if entry_key(line) in survivors]
        listed = {entry_key(line) for line in kept}
        new = [f"{op} | {line} | {UNREAD}" for op, line in dict.fromkeys(survivors) if (op, line) not in listed]
        unread += len(new)
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text("\n".join(comments + [stamp_line(commit, blob_of(p), counts)] + kept + new) + "\n")
        print(f"recorded {path.relative_to(ROOT)}: {counts['killed']} of {counts['mutants']} killed"
              + (f", {len(new)} survivor(s) to read" if new else ""))
    if unread:
        print(f"{unread} survivor(s) are written with the why {UNREAD}: read each, then kill it (a stronger "
              f"contract, or a test) or say why it means the same as the original. Until then the record "
              f"doesn't pass --check-known, which presubmit runs.")
    return 1 if unread else 0


def check_known(name, crate_dir, known):
    """Each listed survivor is still a mutant of its file (of any file, for a crate's one record); each
    per-file record is stamped, names a file the crate mutates, and has no why still UNREAD. Builds
    nothing."""
    sources = crate_sources(crate_dir)
    problems = 0
    if known.whole is not None:
        for op, new in stale_known(known.whole, [p.read_text().split("\n") for p in sources]):
            print(f"  {known.whole_path}: no longer a mutant of {crate_path(name)}: {op} | {new}")
            problems += 1
    for source, (path, entries) in known.records.items():
        rel_path = path.relative_to(ROOT)
        if source not in sources:
            print(f"  {rel_path}: {source.relative_to(ROOT)} isn't one of {name}'s files to mutate (moved, or deleted?)")
            problems += 1
            continue
        if read_stamp(path) is None:
            print(f"  {rel_path}: no stamp: write it with `tools/python/mutants.py {name} --file "
                  f"{source.relative_to(crate_dir / 'src')} --all --record`")
            problems += 1
        for (op, new), why in entries.items():
            if why == UNREAD:
                print(f"  {rel_path}: a survivor still {UNREAD}: read it, then kill it (a stronger contract, or a test) "
                      f"or say why it means the same as the original: {op} | {new}")
                problems += 1
        for op, new in stale_known(entries, [source.read_text().split("\n")]):
            print(f"  {rel_path}: no longer a mutant of {source.relative_to(ROOT)}: {op} | {new}")
            problems += 1
    print(f"{len(known)} listed, {problems} stale")
    return 1 if problems else 0


def coverage(name, crate_dir, known):
    """Each source file's record: current (stamped with the file as it is), stale (the file has changed
    since), or none; and what the current ones' runs found. Builds nothing."""
    rows, total, covered, found = [], 0, 0, dict.fromkeys(COUNTS, 0)
    for source in crate_sources(crate_dir):
        n = len(all_mutants(source.read_text().split("\n")))
        total += n
        rel_src = source.relative_to(ROOT)
        if known.whole is not None:
            rows.append(f"  {rel_src}: {n} mutants, in the crate's one record")
            continue
        path = known.records.get(source, (None,))[0]
        stamp = read_stamp(path) if path else None
        if stamp is None:
            rows.append(f"  {rel_src}: {n} mutants, no record")
        elif stamp["blob"] != blob_of(source):
            rows.append(f"  {rel_src}: {n} mutants, stale: ran at {stamp['commit'][:10]}, and the file has changed since")
        else:
            covered += n
            for k in COUNTS:
                found[k] += stamp[k]
            rows.append(f"  {rel_src}: {n} mutants, current: ran at {stamp['commit'][:10]}, {stamp['killed']} killed, "
                        f"{stamp['survived']} survived, {stamp['timeout']} timed out")
    print("\n".join(rows))
    if known.whole is not None:
        print(f"{name}: one record for every file ({known.whole_path.relative_to(ROOT)}), {total} mutants")
        return 0
    rate = f", {100 * found['killed'] / found['mutants']:.1f}% killed" if found["mutants"] else ""
    print(f"{name}: current records cover {covered} of {total} mutants; their runs: {found['killed']} killed, "
          f"{found['survived']} survived, {found['timeout']} timed out{rate}")
    return 0


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("crate", nargs="?", help="the crate's name, as in crates/GROUP/NAME")
    ap.add_argument("--changed", metavar="BASE",
                    help="sample the crates the head itself changes against BASE, in place of one crate (presubmit)")
    ap.add_argument("--budget", type=int, default=900,
                    help="with --changed: start no mutant after this many seconds of the sample (default 900)")
    ap.add_argument("--rate-count", type=int, default=2,
                    help="with --changed: how many mutants of each changed crate with no record for every file, drawn "
                         "from the whole crate for a kill rate (default 2; 0 skips them)")
    ap.add_argument("--rate-budget", type=int, default=180,
                    help="with --changed: start no second or later kill-rate mutant of a crate after this many seconds "
                         "of the sample (default 180); each crate's first is bound only by --budget")
    ap.add_argument("--no-log", action="store_true", help=f"with --changed: don't append to {RATES}")
    ap.add_argument("--rates", action="store_true",
                    help=f"each crate's kill rate over every sample in {RATES}, and build nothing")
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
                    help="check that each listed survivor is still a mutant of the crate, and each per-file record is "
                         "stamped and names a file the crate has, and build nothing")
    ap.add_argument("--record", action="store_true",
                    help="with --all: write each file's record, tests/mutants/NAME/FILE.txt, stamped with the commit "
                         "(#1710); a survivor not listed yet is written with the why UNREAD, to be read")
    ap.add_argument("--coverage", action="store_true",
                    help="which source files have a current record, a stale one, or none, and build nothing")
    args = ap.parse_args()
    if args.rates:
        rows = rates_summary(ROOT / RATES)
        for crate, samples, n, killed, last, each in rows:
            print((f"{crate}: {killed} of {n} killed ({100 * killed / n:.0f}%) over {samples} sample(s), the last {last}"
                   if n else f"{crate}: {samples} sample(s), none built")
                  + ("" if each is None else f", about {each:.0f} s a mutant"))
        print(f"{len(rows)} crate(s) in {RATES}")
        return 0
    if args.changed:
        if args.crate or args.file or args.only_fn or args.all or args.list or args.known or args.check_known or args.record or args.coverage:
            ap.error("--changed takes no crate, and only --count, --rate-count, --seed, --budget, --rate-budget, --no-log, "
                     "--timeout, --no-tests and --test")
        return sample_changed(args)
    if not args.crate:
        ap.error("give a crate, or --changed BASE")
    name = library_of(args.crate, library_dirs())
    crate_dir, paths, lines_of, rel, mutants = prepare(name, args.file, args.only_fn)
    target = label(name)
    known = Known.load(name, crate_dir, pathlib.Path(args.known) if args.known else None)
    if args.record:
        problem = record_problem(name, args, known, paths)
        if problem:
            ap.error(problem)
    if not args.all:
        mutants = pick(mutants, args.count if args.count is not None else 30, args.seed if args.seed is not None else 1)
    if args.check_known:
        return check_known(name, crate_dir, known)
    if args.coverage:
        return coverage(name, crate_dir, known)
    if args.list:
        for p, i, op, new in mutants:
            print(f"{rel[p]}:{i + 1}: {op}: {new.strip()}")
        print(f"{len(mutants)} mutant(s)")
        return 0

    tests = ([] if args.no_tests else crate_tests(name)) + args.test
    if build(target, args.timeout, tests) != "survived":
        sys.exit(f"error: {target} doesn't build, or its tests don't pass, as it is")
    run = Run(name, known)
    if not run_mutants(run, target, mutants, lines_of, rel, args.timeout, tests):
        return 130
    report(run, lines_of, rel)
    if args.record:
        return record(name, crate_dir, run, paths, lines_of)
    return 1 if run.survivors or run.stale else 0


if __name__ == "__main__":
    sys.exit(main())
