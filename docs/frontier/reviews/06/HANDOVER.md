# RFC 06: hand-over

*2026-12-23, late evening.* The follow-up's five items are done and pushed (#925). Since then the catch-up with the
Julia bug tracker (#245) is done, without builds. The argument is in
[the RFC](../../rfcs/06-inference-as-semantics.md), the evidence in [README.md](README.md). This page is what is
needed to check it, push it and go on.

## State

- **Branch:** `rfc/06`. `origin/rfc/06` and draft PR #925 are at `0d1e1b5`. The catch-up is `6945c24` (evidence) and
  `1714d3b` (the RFC). The commits after them add this page and name
  Julia by version, not by a home-folder path. Not pushed.
- **What the catch-up changed:** only files under `docs/frontier/`. The code on this branch is still what the full
  presubmit passed at `0d1e1b5`: `infer` with stage 0, proved in `crates/verne/eval`.
- **What it settled:** the verdict stands. #918, #930 and #944 bear on this RFC. The catch-up proposed
  declaring them under ADR 0001 at M9. Since 2026-12-24 the plan is to fix them in Julia, with ADR 0001 as the fallback
  (the RFC's Proposal 7).

| Checked | How | Result |
|---|---|---|
| #918 | `probes/broadcast_types.jl` on 1.12.6, 1.13.5, rc1 (default, `-O1`, `--compile=min`), the nightly, 1.14.0-rc1.12, and rc1 with each of the fix's two changes | `probes/expected/broadcast_types.txt`: 1.14 changed 11 of 27 programs |
| #930, #944 | `probes/sparam.jl`, on 1.12.6, 1.13.5, rc1 (default, `-O0`, `-O1`, `--compile=min`), the nightly and 1.14.0-rc1.12 | `probes/expected/sparam.txt` |
| #916 and what its fix leaves | `probes/typeegal_sweep.jl`, 49 texts | 24 show `Core.TypeEgal` on rc1, 11 with the fix, 0 on 1.13.5 |
| No answer moves on the build with twelve fixes | Item 2's runs on 1.14.0-rc1.12 | 0 of 352 cases differ, in both modes, and 0 of 199 signatures (`versions/catchup.txt`) |
| The text | An independent review of the draft | Its findings are in |
| `presubmit.sh --static` at `1714d3b` | rc1 first on `PATH`, `RATTLE` set | passed, exit 0 |

## Final checks

1. **The full presubmit,** in this branch's own worktree, with a clean tree. The user asked to be checked in with first:

   ```bash
   DIFFTEST_PATIENCE=1200 RATTLE=<the Rattle checkout> TMPDIR=<a folder under /var/tmp> \
     PATH=<the folder whose julia is 1.14.0-rc1>:$PATH \
     nice -n 19 taskset -c 16-31 tools/shell/presubmit.sh
   ```

   - **Expected:** the last line is `Presubmit passed for <head>.`, `build/presubmit.ok` holds that hash, and
     `git status` stays clean. No crate changed since `0d1e1b5`, so on a warm cache nothing should be proved again.
   - `DIFFTEST_PATIENCE` is how long a comparison waits for Julia. RFC 04's run failed at the default 300 s, under
     load.
2. **Then the push** (the hub's log has the user's yes, 2026-12-23): `git push origin rfc/06`, and #925's new body (drafted, with the
   coordinating session). Fill in the presubmit's commit there first.
3. **Refresh #922 and #920** from the cards on `rfc/meta` (`meta.py --issue 06`, `meta.py --issue`).
4. **When the prepared `rfc/base` is merged here** (`a72029f`, which holds `main` at `9af4afb` and the path fix `f89e061`),
   two files conflict:
   - `crates/verne/eval/README.md`: keep `main`'s rows for `EvalIr.antt` and `Monad.antt`, and this branch's row for
     `Infer.antt` between them.
   - `docs/frontier/rfcs/06-inference-as-semantics.md`, the paragraph "What 1.14.0-rc1 prints": keep this branch's.

   Then build `//crates/verne/eval`: `infer` hasn't been proved on `main` since #864.

   Done on 2026-12-24, through `rfc/base` `e457179` (`main` at `8b1ec6a`): both conflicts resolved as above, and
   `bazel test //crates/verne/eval //crates/verne/eval:eval_test` passed, `infer` proved.

## Not verified

- ~~**`infer` on current `main`:** see step 4.~~ Proved on `8b1ec6a` (step 4).
- ~~**#944's cause** isn't traced.~~ Traced, and it has a tested fix (2026-12-24).
- ~~**#918's fix** was tried by loading its two changes into rc1. No build has it.~~ Tested on a build of rc1 (2026-12-24).
- **The ADR 0001 cases themselves:** proposed, not written, and no maintainer has agreed.
- **"No program reaches it before M9"** is from reading SPEC and the corpora.

## Left

| What | Forecast | Waits for |
|---|---|---|
| `infer.rt`'s doc: a broadcast calls `infer` only for an empty result (Proposal 2) | one sentence, one build of `eval` | builds. Left out so that this branch's code stays what presubmit passed |
| Stage 0's refusal at each M8 collection site, and the one-sided check against Verne | in the RFC | #27's comprehension item |
| ADR 0001 cases for #918, #930 and #944 | three write-ups, each with the change that first reaches it. Only the fallback, since 2026-12-24 | M9, and whether the reference still has the bugs |
| The next held-out generator passes types as arguments and builds structs | in the RFC, Proposal 4 | stage 1, or the check against Verne |
| RFC 07's note (hub log, 07 → 06), not read into the RFC yet: `World` can be the latest only until M10, not M12, since a `catch` runs in an older world; `infer` needs each global's kind, constant value and declared type; boxing shows in element types (#936) | an edit to the text | whoever takes RFC 06 next |

## Decisions

- **The maintainer:**
  - stage 1 after M9, or refuse until stage 2;
  - `Vector{T}` for M4's types before #27's comprehension item;
  - whether to raise 1.14's `TypeEgal` design upstream;
  - ~~declare #918, #930 and #944 under ADR 0001, or refuse those programs~~: settled on 2026-12-24, fix them in Julia.
- **The user:** nothing more for this branch, but the check-in before the final presubmits.

## Cleanup

- **The worktree:** `bazel clean --expunge` before removing it.
- **Scratch:** the folder `rfc06-scratch` in the user's cache folder. Everything needed from it is committed.
- **Refs:** `review/rfc-06`, `refs/backup/review-rfc-06` and `refs/backup/rfc-06` (`0d1e1b5`). None has a file of
  this RFC that the branch lacks.
