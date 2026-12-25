# RFC 09: hand-over

*2026-12-23, late evening.* The follow-up's five items and the coordinator's corrections are done and
committed. The argument is in [the RFC](../../rfcs/09-foreign-surface-and-text.md), the evidence in
[README.md](README.md). This page is what is needed to check it, push it and go on.

*2026-12-25, the rework of #1065 on `crutcher/a469d9/rfc09-after-unicode`.* The real code below landed
on `main` by itself, as #1437 (napes's, split out by the maintainer's choice, #924, #1392), with what
`main` then asked of a crate: limits (`specs/Allows.antt`, #950), runner tests (#1189) and a `marks`
row. `tools/python/generated.py` has since become `tools/typescript/src/generated.ts` (#1431). So this
branch carries `main`'s `crates/util/unicode`, lexer, `syntax` and generator, and the draft's own
changes to them are dropped. The scratch crates meet the same rules: `table`, `char` and `regex/spec`
declare their limits, and `table` and both dump drivers have tests. The third decision below is
settled: the crate landed first.

## State

- **Branch:** `rfc/09`, cut from `rfc/base` at `730fdc7`. The code is at `ad3941f`; the commit after it
  adds this page. Not pushed, and no PR yet.
- **Real code:** `crates/util/unicode` (new: `isprint` as a generated run table, a binary search proved
  once for any sorted table, `#![total]` and `#![never_panics]`), the lexer's generated Unicode files
  without `isprint`, and 3 lines of `syntax`. Also `tools/julia/unicode_tables.jl`,
  `tools/shell/spec_check.sh` and `tools/python/generated.py`. Everything else is under
  `docs/frontier/`.

| Checked | How | Result |
|---|---|---|
| Every target of the branch proves | `bazel build` of `crates/util/unicode`, `crates/verne/lexer`, `crates/verne/syntax`, and `table`, `char`, `regex/spec` under this folder | proved |
| Each new claim is enforced | `tools/python/plant.py` with each folder's `plants.json` | every plant refused or caught |
| The tables are rc1's | `table/compare.jl` and `migration/compare.jl`, on all 1,114,112 code points | 0 differ in each |
| The tests | `unicode_test`, `lexer_test`, `syntax_matchers_test`, `lex_test`, `parse_test` | all pass |
| The static checks | `presubmit.sh --static`, rc1 first on `PATH`, `RATTLE` set | exit 0 at this page's commit |
| The merge with the prepared `rfc/base` (`a72029f`: `main` at `9af4afb`) | detached worktrees, `git merge --no-commit a72029f`, then builds, tests and checks there | no conflicts. At `b167261`: unicode, lexer and syntax prove, and the five tests pass. At `ad3941f`: `crate_docs.py` and `group_check.py` pass, and unicode and the three scratch crates prove |

## Final checks for the coordinator

1. **The full presubmit,** in the `rfc-09` worktree, with a clean tree:

   ```bash
   RATTLE=<the Rattle checkout> TMPDIR=<a folder under /var/tmp> \
     PATH=<a folder whose julia runs 1.14.0-rc1>:$PATH \
     nice -n 19 taskset -c 16-31 tools/shell/presubmit.sh
   ```

   - **Expected:** the last line is `Presubmit passed for <head>.`, and `git status` stays clean.
   - One run at `587b9ff` failed after 44 s in "The tools' own tests pass", under heavy load. Run alone,
     the 142 tests passed and every mutant list checked, so it looks intermittent; the cause wasn't found.
     If it recurs, run `python3 -m unittest discover -s tools/python -p '*_test.py'` to see which test.
   - The run that the wind-down stopped, at `587b9ff`, had passed all 13 steps before "Everything builds,
     and every proof checks", the tools' tests among them.
2. **The push** (the user's yes: "Push RFC 9 whenever ready"): `git push -u origin rfc/09`, then a draft
   PR against `rfc/base`, labelled `RFC`. Its title and body are drafted in the hand-over folder as
   `09-pr-body.md` (the title is in its first line's comment). Fill in `PRESUBMIT_COMMIT`, and if
   `rfc/base` is pushed at `a72029f` first, its sentence on the base. Set the body with
   `gh api -X PATCH repos/crutcher/verne/pulls/N -F body=@FILE`.
3. **Refresh #924 and #920** from the cards on `rfc/meta` (`meta.py --issue 09`, `meta.py --issue`).

## Not verified

- **Build times** of the `isprint` move: not measured, at the user's word, under heavy contention.
- **The merged tree** was checked for the crates RFC 09 touches, not the whole tree. It first failed
  `crate_docs.py`: `main`'s new marks rule (#950) wants `#![total]` and `#![never_panics]` on every
  library, and the scratch crates lacked them. `ad3941f` adds them. Other RFCs' scratch crates under
  `docs/frontier/reviews/` may meet the same rule once `rfc/base` is merged into their branches.
- **Invalid characters** in the exhaustive tests: they wait for a `Char` value.
- **The tool-test failure** above: not reproduced.

## Left

| What | Forecast | Waits for |
|---|---|---|
| Presubmit runs `isprint`'s comparison | move the driver and `compare.jl` into the crate; one presubmit step after the difftests | the maintainer's yes |
| `iterate-decode` into `crates/util/utf8` | one proof file and a README line | M8 adding `Value::Char` |
| The other tables: categories, widths, case maps, normalization, graphemes | each about what `isprint`'s cost: a generated table, a few lines at each user | adoption; an issue under M10 |
| The foreign-symbol ledger | generated from `ledger/scan.jl` and `lowered.jl` | #101 |
| The Rattle regex matcher | from `regex/spec/`, with a parser, UCP's classes and `RegexMatch`'s widening | Base loading, or a REPL that prints arrays |
| Build times of the move | two builds with a changed input | a quiet machine |

## Decisions

- Is user-program regex a goal, or only Base's own uses?
- Should the Unicode generator read the UCD files, with Julia only as the test oracle?
- Do `crates/util/unicode` and the `isprint` move land on `main` before the rest? #744's layer 3 (`repr`)
  is the first to need them.

## Cleanup

- This session's scratch folder, `rfc09-scratch` in the user's cache folder: dumps, logs, profiles and the
  `julia` wrapper. Nothing in it is needed once the branch is pushed.
- The `rfc-09` worktree: `bazel clean --expunge` in it before removing it.
- The throwaway merge-check worktrees are already removed, their output bases expunged.
- The local tracker's RFC 09 items (T-001 to T-019) say what is done and what is left.
