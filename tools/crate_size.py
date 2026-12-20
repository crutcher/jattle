#!/usr/bin/env python3
"""The size of each Rattle crate, and the time an edit to it takes to reprove (#143).

A build reproves the whole of an edited crate, so a large crate makes every edit slow. AGENTS.md's
rule: split a crate when an edit's reproof passes about 30 seconds. Lines are the cheap proxy for
that, and presubmit warns past the budget here.

    tools/crate_size.py                 lines per crate, largest first; warns past the budget
    tools/crate_size.py --check         the same, and exits 1 if a crate is past the budget
    tools/crate_size.py --time nat      also times a reproof: an edit to nat's root file, then a build

Lines are those of a crate's `src/` (`.rt`), `specs/`, `proofs/` and `lemmas/` (`.antt`).
`--time` adds a comment line to the crate's root file, builds the crate, and restores the file.
Bazel reruns the crate's whole theorem check (one step), though not its dependencies', so this is the
time of any edit to it: a comment, a function body and a spec cost about the same.
"""

import argparse
import pathlib
import re
import subprocess
import sys
import time

ROOT = pathlib.Path(__file__).resolve().parent.parent

# Lines of code, specs and proofs past which presubmit warns. Measured when this was set
# (2026-12-20), an edit reproved in 49 s for syntax (21,000 lines), 5 s for nat (3,600) and 9 s for
# bigfloat (1,300, with harder proofs): a crate reaches 30 s somewhere past 10,000.
BUDGET = 10000

PARTS = {"src": ".rt", "specs": ".antt", "proofs": ".antt", "lemmas": ".antt"}


def crates():
    """Each package with a rattle_library or rattle_binary and a src/: (package, target name)."""
    found = []
    tracked = subprocess.run(["git", "ls-files", "*BUILD.bazel"], cwd=ROOT, capture_output=True, text=True).stdout.split()
    for build in tracked:
        text = (ROOT / build).read_text()
        package = pathlib.Path(build).parent
        if not (ROOT / package / "src").is_dir():
            continue
        for rule in re.finditer(r"rattle_(library|binary)\(\s*name\s*=\s*\"([^\"]+)\"", text):
            found.append((package, rule.group(2)))
            break
    return found


def lines(package):
    total = 0
    for part, suffix in PARTS.items():
        for path in (ROOT / package / part).rglob(f"*{suffix}"):
            total += len(path.read_text().splitlines())
    return total


def root_file(package):
    for name in ("lib.rt", "main.rt"):
        path = ROOT / package / "src" / name
        if path.exists():
            return path
    sys.exit(f"error: {package} has no src/lib.rt or src/main.rt")


def reproof_seconds(package, target):
    """The time to rebuild `target` after an edit to its root file, which is then restored."""
    path = root_file(package)
    original = path.read_bytes()
    label = f"//{package}:{target}"
    # Built first, so that only the edit is timed.
    subprocess.run(["bazel", "build", label], cwd=ROOT, capture_output=True, check=True)
    try:
        path.write_bytes(original + f"// crate_size.py timing edit {time.time()}\n".encode())
        start = time.monotonic()
        done = subprocess.run(["bazel", "build", label], cwd=ROOT, capture_output=True, text=True)
        seconds = time.monotonic() - start
    finally:
        path.write_bytes(original)
    if done.returncode != 0:
        sys.exit(f"error: {label} didn't build:\n{done.stderr[-2000:]}")
    return seconds


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--check", action="store_true", help="exit 1 if a crate is past the budget")
    parser.add_argument("--time", nargs="+", metavar="CRATE", default=[], help="time a reproof of these crates (by name, or package where names repeat)")
    parser.add_argument("--budget", type=int, default=BUDGET, help=f"the line budget (default {BUDGET})")
    args = parser.parse_args()

    sizes = sorted(((lines(package), package, target) for package, target in crates()), reverse=True)
    over = [(n, package, target) for n, package, target in sizes if n > args.budget]
    for n, package, target in sizes:
        mark = "  over the budget" if n > args.budget else ""
        print(f"{n:>7}  {target:<20} {package}{mark}")
    by_name = {}
    for _, package, target in sizes:
        by_name.setdefault(target, []).append((package, target))
        by_name[str(package)] = [(package, target)]
    for name in args.time:
        matches = by_name.get(name.rstrip("/"), [])
        if len(matches) != 1:
            sys.exit(f"error: {name} names {len(matches)} crates: give its package, as crates/nat/laws")
        package, target = matches[0]
        seconds = reproof_seconds(package, target)
        print(f"{package}: an edit reproves in {seconds:.0f} s")
    for n, package, target in over:
        print(f"warning: {target} ({package}) has {n} lines, past the budget of {args.budget}: "
              f"split it (AGENTS.md, #143)", file=sys.stderr)
    return 1 if args.check and over else 0


if __name__ == "__main__":
    sys.exit(main())
