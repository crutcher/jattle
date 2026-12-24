# RFC 03: hand-over

*2026-12-23, evening.* The phase without builds is done. The RFC's verdict block, its Interfaces section and
its Follow-up work hold the results. This page adds what is needed to check, push and continue.

## State

- **Branch:** `rfc/03`, from `rfc/base` at `730fdc7`, so its code is `main` at `4b500b9`. Not pushed. Its
  head is the commit that adds this page.
- **Code read at:** `main` `1bde1a2`, `rfc/02` `33601eb` and `rfc/04` `9c2c82f`. The RFC cites lines there.
- **On it, since `730fdc7`:** the RFC (`docs/frontier/rfcs/03-heap-and-state-interfaces.md`) and this
  folder, from `review/rfc-03` (`c8f4019`). This phase changed only the RFC, plus one comment line in
  `probe.jl`. No file under `crates/` changes.
- **Proved:** nothing new. The spikes in `ghost_heap/` and `presence/` are the review's, unchanged.
- **Settled by reading** (each claim in the RFC is marked *read*, *inferred* or *forecast*):
  - **The interface style:** lenses and zooms, every setter written with record update syntax, and an
    interface's laws as lemmas or as the code store's contracts. It is not a record of heap operations
    that specs compute through. Evidence: #864, #910, #911 and ADR 0003.
  - **Every follow-up item re-forecast** at `1bde1a2`, and the collector designed.
  - **Interning:** keep it.
  - **Drafts:** the `AGENTS.md` sentence and the `docs/SPEC.md:198-205` text, in Would become.
- **Reviewed:** an Opus review of the rewrite, which spot-checked more than 25 citations. Its findings
  were applied in `9b22304`.

## Final checks for the coordinator

1. **The full presubmit,** in this branch's own worktree, with a clean tree:

   ```bash
   RATTLE=<the Rattle checkout> TMPDIR=<a folder under /var/tmp> \
     PATH=<the folder whose julia is 1.14.0-rc1>:$PATH \
     nice -n 19 taskset -c 16-31 tools/shell/presubmit.sh
   ```

   - **Expected:** its last line is `Presubmit passed for <head>.`, and `git status` stays clean.
   - **What is new to Bazel:** `bazel build //...` includes this folder's three Rattle targets:
     - `//docs/frontier/reviews/03/ghost_heap`, a proved library;
     - `//docs/frontier/reviews/03/ghost_heap/rss:rss_unproved`, an unproved binary, built but not run;
     - `//docs/frontier/reviews/03/presence`, a proved library.

     The review built them at `main` `941d256`. They depend only on Rattle's std, and haven't been built
     at `rfc/base`'s pin.
   - No crate's code differs from `rfc/base`, so nothing else should be proved again on a warm cache.
2. **Then the push,** and a draft PR into `rfc/base`, labelled `RFC`. Nothing committed on this branch
   since `730fdc7` names a machine path, a session or an email (checked with `git diff` and `grep`).
3. **Merging `rfc/base`:** a dry run with `git merge-tree --write-tree rfc/03 rfc/base` at `rfc/base`
   `a72029f` merges with no conflict.
4. **Refresh #945 and #920** from the cards: `meta.py --issue 03` and `meta.py --issue`.

## What was run

| Check | At | Result |
|---|---|---|
| `presubmit.sh --static`, with `RATTLE` set and rc1 first on `PATH` | `4debe9c` | passed. Without `RATTLE` the spec check stops, since `../rattle` doesn't resolve from a worktree |
| No machine path, session or email in the branch's additions | `4debe9c` | none (`git diff 730fdc7..rfc/03`, `grep`) |
| Dry merge with `rfc/base` | `a72029f` | clean |
| `meta.py --check` on `rfc/meta` after each card edit | `995fea3`, `6ea6017` | passed |

No Bazel build ran in this phase. The machine's load was about 290 during the wind-down.

## Not verified

- **Everything in this phase is read, not built:** the interface style's evidence, the literal counts, the
  collector's design, the five preservation lemmas, and the drafts' support lines.
- **Inferred and untested:** that marking `list-semigroup` and `list-monoid` `instance abbrev pub` removes
  #910's instance half (`Zoo.antt:141`, `:177`). One build of `eval` would tell.
- **Forecasts:** every size in Follow-up work.
- **The spikes** at `rfc/base`'s Rattle pin (check 1).

## Left

Each item is in the RFC's Follow-up work, with its done-when.

1. **Setter rule:** rewrite `Process`, `Defs`, `Machine`, `Frame` and `RState` with update syntax, then
   measure a new field. The tree evaluator's `State` stays out, under ADR 0008.
   - *Forecast:* at most 5 proof lines (7 with that `State`), 2–3 builds; a new field costs 8+/3−.
   - *Waits for:* nothing.
2. **The `heap` crate and its collector over roots.**
   - *Forecast:* 400–700 lines, 4–8 builds.
   - *Waits for:* nothing.
3. **Validity on `main`'s cell functions,** with collection between top-level statements.
   - *Forecast:* 300–800 lines, 5–10 builds.
   - *Waits for:* item 2. Collection inside calls waits for RFC 02's machine.
4. **The no-interning side, built for comparison.**
   - *Forecast:* under 150 lines, 2–3 builds.
   - *Waits for:* nothing. It is due before RFC 04's item 8.
5. **Amendments:** tie the drafted `AGENTS.md` and `SPEC.md` text to the commits of items 1–4.
6. **One build for #910:** the `instance abbrev` experiment.
   - *Forecast:* one build of `eval`.
   - *Waits for:* nothing.

## Decisions

**For the maintainer:**
- The interface style. *Suggested: yes.*
- Keeping `apply`'s interning, before RFC 04's item 8 (its Q7). *Suggested: yes.*
- Whether completeness of collection is proved or tested.
- Whether validity is a ghost field of `Machine` or clauses on the heap functions. *Suggested:* try the
  ghost field first.
- Closures before or after M8.
- Where M8's `Memory` goes in the spec's heap.

**Not filed:** the two Rattle asks under Interfaces, which extend #910 and #911. #910 and #911 are "notes
only".

## Cleanup

- **Worktree:** this branch's worktree ran no Bazel command, so it can be removed once pushed, with no
  `bazel clean --expunge`.
- **Scratch:** the phase's local scratch folder and a `TMPDIR` folder for the static check. The report to
  the coordinator names both. Neither is committed.
- **Backup refs:** none made.
