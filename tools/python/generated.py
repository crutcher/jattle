#!/usr/bin/env python3
"""The generated files, and a check that each matches its generator (#141).

    tools/python/generated.py           list each generator, its outputs, and what it needs
    tools/python/generated.py --check   rerun each generator that can run here, and report any output that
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

from toolkit import ROOT, have_reference_julia, reference_julia
from crate_dirs import crate_dir, crate_dirs, crate_path, label

# (generator, how to run it, outputs, needs): needs is None, "julia" (the reference Julia), or a reason
# it can't be rerun as a check.
GENERATORS = [
    ("tools/python/kinds.py", ["python3", "tools/python/kinds.py"],
     [f"{crate_path('lexer')}/src/kinds.rt", f"{crate_path('lexer')}/specs/Kinds.antt", f"{crate_path('lexer')}/lemmas/Kinds.antt", f"{crate_path('lexer')}/proofs/Kinds.antt"], None),
    (f"{crate_path('syntax')}/matchers/names.py", ["python3", f"{crate_path('syntax')}/matchers/names.py"],
     [f"{crate_path('lexer')}/src/names.rt", f"{crate_path('syntax')}/matchers/src/names.rt"], None),
    ("tools/python/classes.py", ["python3", "tools/python/classes.py"],
     [f"{crate_path('syntax')}/specs/Classes.antt", f"{crate_path('syntax')}/src/classes.rt", f"{crate_path('syntax')}/lemmas/Classes.antt"], "julia"),
    ("tools/julia/unicode_tables.jl", ["julia", "--startup-file=no", "tools/julia/unicode_tables.jl"],
     [f"{crate_path('lexer')}/specs/Unicode.antt", f"{crate_path('lexer')}/src/unicode.rt", f"{crate_path('lexer')}/proofs/UnicodeTables.antt",
      f"{crate_path('unicode')}/src/print.rt", f"{crate_path('unicode')}/specs/Print.antt", f"{crate_path('unicode')}/proofs/Tables.antt"], "julia"),
    ("tools/julia/base_names.jl", ["julia", "--startup-file=no", "tools/julia/base_names.jl"],
     [f"{crate_path('eval')}/src/base_names.rt", f"{crate_path('eval')}/specs/BaseNames.antt"], "julia"),
    ("tools/julia/builtin_types.jl", ["julia", "--startup-file=no", "tools/julia/builtin_types.jl"],
     [f"{crate_path('types')}/src/builtins.rt"], "julia"),
    ("tools/julia/nfc_tables.jl", ["julia", "--startup-file=no", "tools/julia/nfc_tables.jl"],
     [f"{crate_path('normalize')}/src/tables.rt", f"{crate_path('normalize')}/src/samples.rt"], "julia"),
    ("tools/python/answer_unfolded.py", None,
     [f"{crate_path('lexer')}/proofs/LexerUnfolded.antt", f"{crate_path('lexer')}/proofs/LiteralsUnfolded.antt", f"{crate_path('lexer')}/proofs/OpsUnfolded.antt"],
     "answers the goals `lexer.dev` reports open, so a rerun needs the three files emptied and a Bazel run"),
]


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
    have_julia = have_reference_julia()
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
