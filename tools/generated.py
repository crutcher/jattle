#!/usr/bin/env python3
"""The generated files, and a check that each matches its generator (#141).

    tools/generated.py           list each generator, its outputs, and what it needs
    tools/generated.py --check   rerun each generator that can run here, and report any output that
                                 differs from the checked-in file

Every generator writes its files in place, so the check saves each output's bytes, reruns the
generator, compares, and always writes the saved bytes back: the working tree is left as it was,
clean or not. A generator that needs Julia runs only under the reference Julia
(tools/reference_julia); one that is not a pure function of the sources is listed, not run.
"""
import argparse
import pathlib
import subprocess
import sys

ROOT = pathlib.Path(__file__).resolve().parent.parent

# (generator, how to run it, outputs, needs): needs is None, "julia" (the reference Julia), or a reason
# it can't be rerun as a check.
GENERATORS = [
    ("tools/kinds.py", ["python3", "tools/kinds.py"],
     ["crates/lexer/src/kinds.rt", "crates/lexer/specs/Kinds.antt", "crates/lexer/lemmas/Kinds.antt", "crates/lexer/proofs/Kinds.antt"], None),
    ("crates/syntax/matchers/names.py", ["python3", "crates/syntax/matchers/names.py"],
     ["crates/lexer/src/names.rt", "crates/syntax/matchers/src/names.rt"], None),
    ("tools/classes.py", ["python3", "tools/classes.py"],
     ["crates/syntax/specs/Classes.antt", "crates/syntax/src/classes.rt", "crates/syntax/lemmas/Classes.antt"], "julia"),
    ("tools/unicode_tables.jl", ["julia", "--startup-file=no", "tools/unicode_tables.jl"],
     ["crates/lexer/specs/Unicode.antt", "crates/lexer/src/unicode.rt", "crates/lexer/proofs/UnicodeTables.antt"], "julia"),
    ("tools/base_names.jl", ["julia", "--startup-file=no", "tools/base_names.jl"],
     ["crates/eval/src/base_names.rt", "crates/eval/specs/BaseNames.antt"], "julia"),
    ("tools/builtin_types.jl", ["julia", "--startup-file=no", "tools/builtin_types.jl"],
     ["crates/types/src/builtins.rt"], "julia"),
    ("tools/nfc_tables.jl", ["julia", "--startup-file=no", "tools/nfc_tables.jl"],
     ["crates/normalize/src/tables.rt", "crates/normalize/src/samples.rt"], "julia"),
    ("tools/answer_unfolded.py", None,
     ["crates/lexer/proofs/LexerUnfolded.antt", "crates/lexer/proofs/LiteralsUnfolded.antt", "crates/lexer/proofs/OpsUnfolded.antt"],
     "answers the goals `lexer.dev` reports open, so a rerun needs the three files emptied and a Bazel run"),
]


def reference_julia():
    return (ROOT / "tools" / "reference_julia").read_text().strip()


def julia_version():
    try:
        out = subprocess.run(["julia", "--startup-file=no", "-e", "print(VERSION)"], capture_output=True, text=True, timeout=120)
        return out.stdout.strip()
    except (OSError, subprocess.TimeoutExpired):
        return None


def check_one(command, outputs):
    """Rerun one generator; the outputs that differ from what was there. The files are restored."""
    saved = {o: (ROOT / o).read_bytes() if (ROOT / o).exists() else None for o in outputs}
    try:
        run = subprocess.run(command, cwd=ROOT, capture_output=True, text=True)
        if run.returncode != 0:
            return None, run.stderr.strip().splitlines()[-1:] or ["failed"]
        return [o for o in outputs if ((ROOT / o).read_bytes() if (ROOT / o).exists() else None) != saved[o]], None
    finally:
        for o, data in saved.items():
            if data is None:
                (ROOT / o).unlink(missing_ok=True)
            else:
                (ROOT / o).write_bytes(data)


def main():
    ap = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    ap.add_argument("--check", action="store_true", help="rerun the generators and compare")
    args = ap.parse_args()
    if not args.check:
        for gen, _, outputs, needs in GENERATORS:
            print(f"{gen}: {', '.join(outputs)}" + (f" (needs {needs})" if needs else ""))
        return 0
    have_julia = julia_version() == reference_julia()
    bad = 0
    for gen, command, outputs, needs in GENERATORS:
        if needs not in (None, "julia"):
            print(f"{gen}: not rerun ({needs})")
            continue
        if needs == "julia" and not have_julia:
            print(f"{gen}: skipped, since julia {reference_julia()} isn't on the path")
            continue
        differ, err = check_one(command, outputs)
        if err:
            print(f"{gen}: the generator failed: {' '.join(err)}")
            bad += 1
        elif differ:
            print(f"{gen}: differs from its generator: {', '.join(differ)}")
            bad += 1
        else:
            print(f"{gen}: current")
    return 1 if bad else 0


if __name__ == "__main__":
    sys.exit(main())
