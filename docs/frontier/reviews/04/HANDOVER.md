# RFC 04: hand-over

*2026-12-23, evening.* The phase without builds is done. The open questions (Q1–Q7), the next steps in order,
the dependencies and the points for the cross-RFC review are in the RFC, under
[Where this stands](../../rfcs/04-reference-semantics-and-coverage.md#where-this-stands). This page adds what
is needed to check, push and continue.

## State

- **Branch:** `rfc/04`, from `rfc/base` (`730fdc7`, so its code is `main` at `4b500b9`). Not pushed. Its head is
  the commit that adds this page, or a later one.
- **On it:** ADR 0008 (Proposed), three ledger rows, `open: #975` since #975 was filed (they named #946 before), `tools/typescript/src/escapes.ts` with its
  tests and one warning step in `presubmit.sh`, the RFC, and this folder.
- **Proved:** nothing new. No file under `crates/` changes but two `PROOFS.md`.

## Final checks

1. **The full presubmit,** in this branch's own worktree, with a clean tree:

   ```bash
   DIFFTEST_PATIENCE=1200 RATTLE=<the Rattle checkout> TMPDIR=<a folder under /var/tmp> \
     PATH=<the folder whose julia is 1.14.0-rc1>:$PATH \
     nice -n 19 taskset -c 16-31 tools/shell/presubmit.sh
   ```

   - **Expected:** its last line is `Presubmit passed for <head>.`, and `build/presubmit.ok` holds that hash,
     which the pre-push hook reads. `git status` stays clean, since regenerating the conformance outputs
     changes nothing.
   - `RATTLE` is needed from a worktree that isn't beside the Rattle checkout: the spec check stops without it.
     `user.bazelrc` must also name that checkout, and this worktree's does.
   - `DIFFTEST_PATIENCE` is how long, in seconds, a comparison waits for Julia. At the default 300 the first
     run failed (below).
   - Nothing should be proved again on a warm cache, since no crate's code differs from `rfc/base`.
2. **Then the push,** and a draft PR into `rfc/base`, labelled `RFC`. No commit of this branch since `rfc/base`
   names a machine path, a session or an email. The files that `rfc/base` itself carries do name a path; the
   hub's log has the fix.
3. **`main` is merged** through `rfc/base` (`e457179`, `main` at `8b1ec6a`). Only `adr/README.md` conflicted.
   Main's ADRs 0004 to 0007 took this ADR's number, so it is now ADR 0008 (`adr/0008-reference-semantics/`), and
   RFCs 03 and 11 and the hub say 0008 too. If `main` adds another ADR first, renumber again.
4. **Refresh #946 and #920** from the cards (`meta.py --issue 04`, `meta.py --issue`).

## What was run

| Check | At | Result |
|---|---|---|
| `presubmit.sh --static`, in one go, `RATTLE` and rc1 set | `9c2c82f` | passed |
| Full presubmit, first run | `9c2c82f` | **failed** at the third of ten comparisons with Julia. Before that, all passed: every build and proof, the 21 test targets, the long file, the binary on the conformance programs, and the comparisons of `ast` and `base`. For `bigfloat`, Julia gave no first answer in 300 s, with the machine's load at about 250 |
| `difftest.py bigfloat --fuzz 5000 --seed 1`, alone | `9c2c82f` | 5,004 agree, 0 differ |
| Full presubmit, second run | `9c2c82f` | stopped on purpose at the wind-down, after the builds and tests had passed |

Later commits change only documents under `docs/frontier/`.

## Not verified

- **Never reached by a full run:** the comparisons of `bigint`, `cli`, `eval`, `lower`, `nat`, `syntax` and
  `types`, the check of jtree's printer, and the regeneration of the conformance outputs.
- **By reading only:** every claim about RFC 02's machine and what waits for it; that `has_def` false would make
  `A()` end as `Unsupported`; the claims table's lines.
- **Forecasts:** all sizes for items 1–4 and 8.
- **Approximate:** the coverage counts, which read syntax ([README.md](README.md)).

## Left

Scope and "done when" for each are in the RFC's Follow-up work.

| Item | Forecast, lines | Waits for |
|---|---|---|
| a conformance program that calls a declared abstract type | a few | builds |
| 1. `r_type_decl` on `main` (port `a174896` by hand) | 130–160 | builds, and `main` merged into `rfc/04` |
| 3. `r_fn_decl` | 100–200 | item 1 |
| 2. the bridge | 100–150 | its lemma: `rfc/02` as it is. Its corollary: RFC 02's item 3 |
| 4. the program-level theorem | 180–300 | item 2 |
| 8. definitions and calls | 950–1,750 | items 1–4, RFC 02's item 3, #795, Q5–Q7 |

## Decisions

- **The maintainer:** Q1 (accept ADR 0008), Q2 (keep the tree evaluator, frozen at M4), Q3 (one `proof-debt`
  issue under #26), and Q7 with RFC 03.
- **The user:** whether to push `rfc/04` and open its draft PR. They asked for the branch to be up, and then for
  the full presubmit to wait for a quieter machine.

## Cleanup

- **The worktree:** `bazel clean --expunge` before removing it. `tools/typescript/node_modules` is ignored by
  git and can go with it.
- **Scratch:** the folder `rfc04-scratch` in the user's cache folder. It holds logs, extracted copies of `main`
  and drafts. Everything needed from it is committed.
- **Refs:** `review/rfc-04` holds the spike `a174896`. Keep it until item 1 lands. `refs/backup/rfc-04` is at
  `9c2c82f`, behind this branch.

**Added by the coordinator (2026-12-23, late):** #975, the `proof-debt` checklist under #26, is filed, and
the three rows cite it. Since 2026-12-24 a comment above each run of the nine clauses cites it too
(`Refine.antt` above `Supp`'s five, `Desugar.antt` above `has_def`'s four), so `escapes.ts` warns of none.
The comments change `lower`'s files, so its proofs are checked again in the full presubmit, not before.
