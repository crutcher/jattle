"""check_names.py: no tracked text names one of `expect`'s checks without its qualifier (#980, ADR 0005).

The checks are named for their environment: `verify_that_pure!`, `verify_that_why!`, `expect_that_pure!`,
`expect_that_io!`, `assert_that_panics!`, `verify_true_pure!`, `expect_true_pure!`, `expect_true_io!`, and
`prove_that!`/`prove_true!`. A bare `verify_that!`, `expect_that!`, `assert_that!`, `verify_true!` or
`expect_true!` is a name from before the qualifiers. A line that names googletest is exempt: googletest-rust's
own macros have the bare names."""
import re
import subprocess
import sys

BARE = re.compile(r"(?<![\w$:])(verify_that|expect_that|assert_that|verify_true|expect_true)!")


def problems(path, text):
    """Each `path:line: name!` that names a check without its qualifier."""
    found = []
    for number, line in enumerate(text.split("\n"), 1):
        if "googletest" in line:
            continue
        for m in BARE.finditer(line):
            found.append(f"{path}:{number}: {m.group(0)}")
    return found


def main():
    files = subprocess.run(["git", "ls-files", "*.md", "*.rt"], capture_output=True, text=True, check=True).stdout.split()
    found = []
    for path in files:
        if path.startswith("adr/"):
            continue  # decisions keep their words
        with open(path, encoding="utf-8", errors="replace") as f:
            found += problems(path, f.read())
    for problem in found:
        print(problem)
    if found:
        print(f"{len(found)} check(s) named without a qualifier: see the expect crate's README", file=sys.stderr)
    return 1 if found else 0


if __name__ == "__main__":
    sys.exit(main())
