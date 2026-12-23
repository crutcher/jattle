# RFC 07: hand-over (2026-12-23)

The follow-up's phase without builds is done. What is left needs builds.

## State

- **Branch** `rfc/07`, not pushed. Its commits, oldest first: `9b82921` and `7245646` (SPEC.md), `8491571` (AGENTS.md),
  and the one that adds this file (the RFC, the review folder, the probes).
- **Done:** items 0, 1 and 6 of the RFC's follow-up work, and the research on world age, macro worlds, globals and
  `infer`, and the `Name` recount. Items 2 to 5 have forecasts counted at `main` `1bde1a2`.
- **`8491571` stands alone.** It says in AGENTS.md that the reference is Julia 1.14, and where 1.14 reads code as
  edition 1.13. The user asked for that, and it reaches `main` only when someone ships it: cherry-pick it.
- **Checked:** every Julia claim by a probe on 1.14.0-rc1 or in the source at the tag; the corrected counts by two
  scripts that agree; `crate_docs.py` and `group_check.py` after the SPEC edits. A separate reviewer read the RFC,
  and its findings are applied.

## Final checks for the coordinator

1. `tools/shell/presubmit.sh --static`, from the worktree. Expected: pass, as each of its steps did here. Only documents
   and scripts under `docs/frontier/` changed, and no crate.
2. The full presubmit before any push, with rc1 first on `PATH`, `RATTLE` set, and `TMPDIR` on disk.
3. To rerun a probe: `tools/shell/julia_probe.sh docs/frontier/reviews/07/probes/NAME.jl`, and compare with
   `probes/expected/NAME.out`. World numbers and the names in `gensym`s may differ, and nothing else. `JULIA_SRC` must
   name an export of the tag for `base_macro_world.jl` and `base_counts.jl`.
4. The draft PR against `rfc/base`: its body is drafted with the other hand-overs (`07-pr-body.md`). AGENTS.md's commit
   is in it, and also belongs on `main` by itself.

## Not verified

- The routes and line counts for the `Name` record and the layer beside the span: by reading.
- Verne's wrong answers for old types were seen on a binary built from `main` at 21:18 on 2026-12-23. Not on a newer
  one.
- The rows of README §9 without a †: a subagent's probes, not rerun.
- Base under the two lowerers was compared in the finished image, not during bootstrap.
- "The order of calls that changes in Base is harmless": from reading some of those bodies.

## Left

| Item | Forecast | Waits for |
|---|---|---|
| 2. The `Name` abbreviation | 65 spec lines, one build | nothing |
| 3. The record `Name` | about 23 spec lines more, 103 code lines in three files, nine lemmas of which seven change; three to five build cycles | item 2 |
| 4. The layer beside the span | 10 literals, about 21 patterns: about 55 lines; two or three build cycles | item 3 |
| 5. Timings on a quiet machine | one build, about an hour | load under 14; better after quick fix 14 |

## Decisions that wait

- **The user or the maintainer:** file the two Verne bugs? An old type's value prints as the new type's (wider than
  #773), and an old type's constructor builds the new type. Both are on programs that `main` accepts today.
- **The patches work:** the eight candidates in README §8, and #939's wider reach (§10).
- **The maintainer:** the RFC's open questions.
- **Quick fix 01:** `lower/README.md:179` and `lower/specs/Reval.antt:9-10` still have the old sentence.
- **The difftest drivers** run programs as edition 1.13: `Module()` in `programs.jl:22`, `eval.jl:33`, `cli.jl:24` and
  `lower.jl:21`, and `Meta.parse` without `mod` in `lower.jl:48` (all in `tools/julia/difftest/`). It is on the local
  tracker as T-021.

## Cleanup

- The session's scratch folder, `rfc07-scratch` under the user's cache folder: exports of Julia's tag and of `main`,
  and raw outputs. All that the RFC cites is committed.
- No Bazel build ran in this worktree, so there is no output base to expunge.
