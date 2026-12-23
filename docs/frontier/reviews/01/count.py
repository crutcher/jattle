#!/usr/bin/env python3
"""RFC 01 review, experiment step 2: what moving `unsupported` and `exhausted` out of `Exception`, and
adding a third `Outcome`, touches. Counts lines at a commit (default 7f00e9a) under crates/verne/, by
crate and by kind of file. Run from the repository: `python3 docs/frontier/reviews/01/count.py [COMMIT]`.

Kinds of line:
  make_unsup   a line that builds `unsupported` (`thrown unsupported`, `fail unsupported`, `throw unsupported`,
               `Exception::Unsupported` outside a match arm): a mechanical rename when it becomes an abort.
  read_lim     a line that examines `unsupported`/`exhausted`/`stack_overflow` as a case: on a clause's
               left side or in an arm's pattern (AnTT), or before `=>` (Rattle). The places whose meaning
               changes; building one in an expression doesn't count.
  split_out    a split on an outcome: an arm or clause pattern on `thrown`/`ok` (AnTT) or
               `Outcome::Thrown`/`Outcome::Ok` in a match arm (Rattle). Each gains a case.
  split_step   a split on the step monad or a call's result: `| fail`/`| done` arms, `Valued::Fail`.
  split_run    a split on `Result`/`Run`: `out_of_fuel` / `Run::OutOfFuel` arms and patterns.
"""
import re, subprocess, sys, collections

commit = sys.argv[1] if len(sys.argv) > 1 else "7f00e9a"
files = subprocess.run(["git", "ls-tree", "-r", "--name-only", commit, "crates/verne/"],
                       capture_output=True, text=True, check=True).stdout.split()

def kind_of(path):
    if path.endswith(".antt"):
        for k in ("specs", "proofs", "lemmas"):
            if f"/{k}/" in path:
                return k
        return "antt-other"
    if path.endswith(".rt"):
        return "tests-rt" if ("test" in path.rsplit("/", 1)[-1] or "/tests/" in path) else "rt"
    return None

ANTT = {
    "make_unsup": re.compile(r"\b(thrown|fail|throw)\s+unsupported\b"),
    "read_lim": None,  # by read_lim_antt below: the pattern side of a clause or an arm
    "split_out": re.compile(r"(\|\s*(thrown|ok)\b[^↦|]*↦|^\S.*\((thrown|ok) \w+\).*=)"),
    "split_step": re.compile(r"(\|\s*(fail|done)\b[^↦|]*↦|^\S.*\((fail|done) \w+[^)]*\).*=)"),
    "split_run": re.compile(r"(\|\s*(out_of_fuel|finished)\b[^↦|]*↦|^\S.*\b(out_of_fuel|\(finished)\b.*=)"),
}
RT = {
    "make_unsup": re.compile(r"Exception::Unsupported(?!\s*=>)"),
    "read_lim": re.compile(r"Exception::(Unsupported|Exhausted|StackOverflowError)\)*\s*=>"),
    "split_out": re.compile(r"Outcome::(Thrown|Ok)\b.*=>"),
    "split_step": re.compile(r"Valued::(Fail|Done)\b.*=>"),
    "split_run": re.compile(r"Run::(OutOfFuel|Finished)\b.*=>"),
}

LIMIT = re.compile(r"\b(unsupported|exhausted|stack_overflow)\b")
ARM = re.compile(r"\|([^|↦]*)↦")

def read_lim_antt(line):
    """A limit on a clause's left side (a line at column 0 with ` = `) or in an arm's pattern."""
    if line[:1].strip() and " = " in line and not line.startswith(("from ", "use ", "abbrev ", "pub ", "data ")):
        if LIMIT.search(line.split(" = ", 1)[0]):
            return True
    return any(LIMIT.search(m.group(1)) for m in ARM.finditer(line))

counts = collections.defaultdict(collections.Counter)
for f in files:
    k = kind_of(f)
    if not k:
        continue
    crate = f.split("/")[2]
    text = subprocess.run(["git", "show", f"{commit}:{f}"], capture_output=True, text=True).stdout
    pats = ANTT if f.endswith(".antt") else RT
    for line in text.splitlines():
        if line.lstrip().startswith("--") or line.lstrip().startswith("//"):
            continue
        for name, p in pats.items():
            if p is None:
                hit = read_lim_antt(line)
            else:
                hit = p.search(line)
            if hit:
                counts[(crate, k)][name] += 1

cols = list(ANTT)
print("| crate | kind | " + " | ".join(cols) + " |")
print("|---|---|" + "---|" * len(cols))
tot = collections.Counter()
for (crate, k) in sorted(counts):
    c = counts[(crate, k)]
    tot.update(c)
    print(f"| {crate} | {k} | " + " | ".join(str(c[x]) for x in cols) + " |")
print("| **all** | | " + " | ".join(f"**{tot[x]}**" for x in cols) + " |")
