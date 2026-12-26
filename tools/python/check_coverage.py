#!/usr/bin/env python3
"""The M4 type checker's coverage of M4 programs (#2127): what share of the generator's statements
`crates/verne/lower/proofs/CheckSound.antt`'s `chk_top` accepts, and so proves `Stable`.

    tools/python/check_coverage.py                         3000 programs from `gen_m4_program`, seed 1000
    tools/python/check_coverage.py --programs 500 --seed 7
    tools/python/check_coverage.py --agree 15              also write proofs/CheckAgree.antt: the first 15
                                                           programs' answers, each a `refl` proof of the kernel's `chk_top`
    tools/python/check_coverage.py --rows                  the checker's table, from `Base.return_types`

The checking is `tools/julia/check_coverage.jl`, a mirror of `chk_top` over Julia's `Meta.parseall`, run through
`tools/shell/julia_probe.sh`. Each program's declarations come from its own code: a top-level assignment
whose right side checks (re-)declares its global with that side's type, from then on (`env_top`). `--agree` keeps the mirror
honest: a build of `lower` checks each of its answers against the kernel's `chk_top`.
"""

import argparse
import pathlib
import random
import subprocess
import sys
import tempfile

from crate_dirs import crate_dir
from toolkit import ROOT

sys.path.insert(0, str(ROOT / "tools/python"))

MIRROR = ROOT / "tools/julia/check_coverage.jl"
PROBE = ROOT / "tools/shell/julia_probe.sh"
AGREE = crate_dir("lower") / "proofs/CheckAgree.antt"
SEP = "\n#==CASE==#\n"
ANSWER = {"Int": "some tint", "Bool": "some tbool", "Float": "some tfloat", "Nothing": "some tnothing",
          "None": "some tnone", "refused": "none"}
# The definitions the kernel opens to lex, parse and check a program.
UNFOLD = " ".join("""
lx.code lx.with_suffix lx.takes_suffix lx.operator_token lx.equals lx.less lx.greater lx.plus lx.minus lx.star
lx.slash lx.percent lx.caret lx.bar lx.ampersand lx.exclaim lx.with_equals lx.after_dot lx.non_ascii_char
lx.non_ascii_symbol
Rattle.syntax.specs.Classes.prec Rattle.syntax.specs.Classes.is_operator Rattle.syntax.specs.Classes.is_literal
Rattle.syntax.specs.Classes.is_contextual_keyword Rattle.syntax.specs.Classes.is_error
Rattle.syntax.specs.Classes.is_number Rattle.syntax.specs.Classes.is_keyword
Rattle.syntax.specs.Classes.is_takes_suffix_flag
Rattle.lexer.specs.Unicode.is_operator_suffix Rattle.lexer.specs.Unicode.is_space
Rattle.lexer.specs.Unicode.is_identifier Rattle.lexer.specs.Unicode.is_identifier_start
Rattle.lexer.specs.Unicode.is_operator Rattle.lexer.specs.Unicode.is_operator_without_suffix
Rattle.eval.specs.Builtins.call Rattle.eval.specs.Builtins.printed_raw Rattle.eval.specs.BaseNames.is_base_export
Rattle.unicode.specs.GraphemeTable.property
Rattle.normalize.specs.decomp_of Rattle.normalize.specs.decomp_index Rattle.normalize.specs.ccc
Rattle.normalize.specs.comp_index
""".split())


def programs(count, seed):
    """`count` programs from eval's M4 generator, each from its own stream (seed, seed + 1, ...)."""
    import difftest
    from difftest_gens.common import gen_m4_program
    out = []
    for i in range(count):
        v = gen_m4_program(difftest.Choices(rng=random.Random(seed + i)))
        out.append(v.to_bytes((v.bit_length() + 7) // 8, "big").decode())
    return out


def antt_bytes(src):
    """A program as an AnTT `bytes` literal's text, ending in a newline."""
    if not src.endswith("\n"):
        src += "\n"
    return src.replace("\\", "\\\\").replace('"', '\\"').replace("\n", "\\n")


def antt_env(decls):
    """The declarations `x=Int,y=Bool` as a `TyEnv`."""
    items = [d.split("=") for d in decls.split(",") if d]
    return " ∷ ".join(f'(bytes "{n}", t{t.lower()})' for n, t in items) + (" ∷ []" if items else "[]")


def agree_file(progs, dump, count):
    """CheckAgree.antt: each statement of the first `count` programs, with the mirror's answer as a `refl`."""
    lines = ["from RattleGenerated.Prelude use ThisTarget", "mod CheckAgree ⦃this_target : ThisTarget⦄ where", "",
             "-- Written by tools/python/check_coverage.py --agree (#2127): the coverage mirror's answers, each checked",
             "-- against the kernel's `chk_top` by `refl`. Programs from `gen_m4_program`; rewrite, don't edit.",
             "from Prim.Native.Nat use ℕ, suc, zero", "from std.List use List, [], ◌∷◌", "from std.Option use Option, some, none",
             "from std.Path use refl, ◌≡◌", "from text.TextBytes use bytes", "use Rattle.lexer.specs.Lex as lx",
             "use Rattle.ast.specs as ast", "from Rattle.ast.specs use Expr, kw", "from Rattle.lower.specs.Run use flat",
             "from Rattle.lower.crate.proofs.Claims use program_of",
             "from Rattle.lower.crate.proofs.Check use Ty, tint, tbool, tfloat, tnothing, tnone",
             "from Rattle.lower.crate.proofs.CheckSound use chk_top", "",
             "abbrev pub nth : List Expr → ℕ → Expr", "nth [] k = kw", "nth (x ∷ xs) zero = x", "nth (x ∷ xs) (suc k) = nth xs k", ""]
    for pi in range(1, count + 1):
        lines += [f"abbrev pub p{pi} : List Expr", f'p{pi} = (flat (ast.spine (program_of (bytes "{antt_bytes(progs[pi - 1])}"))).1)', ""]
        for p, si, decls, ans in dump:
            if p == pi:
                lines += [f"pub a{pi}-{si} : chk_top 16 ({antt_env(decls)}) (nth p{pi} {si - 1}) ≡ {ANSWER[ans]}",
                          f"unfolding {UNFOLD}", f"a{pi}-{si} = refl", ""]
    return "\n".join(lines)


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--programs", type=int, default=3000)
    ap.add_argument("--seed", type=int, default=1000)
    ap.add_argument("--agree", type=int, default=0, metavar="N", help="write CheckAgree.antt for the first N programs")
    ap.add_argument("--rows", action="store_true", help="print the checker's table and stop")
    args = ap.parse_args()
    if args.rows:
        sys.exit(subprocess.run([str(PROBE), str(MIRROR), "rows"]).returncode)
    progs = programs(args.programs, args.seed)
    with tempfile.TemporaryDirectory() as tmp:
        src, dump = pathlib.Path(tmp, "programs.txt"), pathlib.Path(tmp, "dump.tsv")
        src.write_text(SEP.join(progs))
        run = subprocess.run([str(PROBE), str(MIRROR), "measure", str(src), str(dump)], capture_output=True, text=True)
        sys.stdout.write(run.stdout)
        if run.returncode != 0:
            sys.stderr.write(run.stderr)
            sys.exit(run.returncode)
        records = [(int(p), int(s), d, a) for p, s, d, a in (l.split("\t") for l in dump.read_text().splitlines())]
    if args.agree:
        AGREE.write_text(agree_file(progs, records, args.agree) + "\n")
        n = sum(1 for r in records if r[0] <= args.agree)
        print(f"wrote {AGREE.relative_to(ROOT)}: {n} statements; a build of lower checks them")


if __name__ == "__main__":
    main()
