# RFC 02 follow-up: hand-over

2026-12-24. Branch `rfc/02`, rebased onto `origin/main` `1bde1a2` (after #864); its head is the commit
that adds this file. The RFC's own account is in `docs/frontier/rfcs/02-the-machine.md`: the follow-up
verdict (adopt), "The follow-up, measured", and "Chosen in the follow-up".

## State

| Item | State | Commits |
|---|---|---|
| 1. Port the spec spike | proved | `2cd0792` |
| 2. Prove the code's stack loop | proved, 12 plants refused | `33601eb`, `9ad372b`, `facc976` |
| 3. `eval_ir_in` on the machine, the recursion deleted | proved | `cca07a3` |
| 4. Measure the proved machine | measured | `3c164a8`, `07c24d6` |
| 5. Stream the trace | not started | |
| 6. `Unwinds` in `Refine.antt` | not started; an unchecked draft exists outside the branch | |

What was checked, and how:
- `bazel build //crates/verne/eval //crates/verne/lower //crates/verne/cli` and the proved
  `verne_big`/`verne_small` pass (cold theorem checks, load about 80).
- `bazel test //crates/verne/eval:eval_test //crates/verne/lower:lower_test //crates/verne/cli:cli_test
  //tests/conformance/run_check:run_test` passes.
- 107 conformance programs give the same stdout, stderr and exit status from the recursive and stack
  binaries.
- `crate_docs.py`, `group_check.py` and presubmit's naming check pass, and `git grep` finds no local
  paths.
- Plants, from `plants-machine.json`:
  - 3 were refused by full builds before the rebase, judged by exit code.
  - 9 were refused by eval's trial check (`eval.dev`) after the rebase, each matched to the goal it names.
  - After item 3, every anchor still matches. The spec's absolute-depth plant now uses the literal
    `100000`, since item 3 deleted `depth`, and `moved-above` refuses it again (`.dev`, 2026-12-24).
- **The `Refine.antt:46` import fix is done.** It is in `33601eb`: `s_eval_ir` comes from
  `Rattle.eval.specs.EvalIr`, and `s_eval_ir-flat` from `Rattle.eval.specs.Lemmas.Machine`.
- **RFC 04's ask holds.** `eval_ir_in` clears the process's bodies on entry and restores them after,
  in the code (`eval/src/eval_ir.rt:1071-1082`) and in its proved spec (`eval/specs/EvalIr.antt:658-661`:
  `pr.with_bodies none p` in, `pr.with_bodies (Process.bodies p)` out). The bodies reach the machine
  only as `s_run`'s own argument.

## Final checks for the coordinator

1. **The full presubmit** on `rfc/02`: `tools/shell/presubmit.sh`, with the reference Julia
   1.14.0-rc1 first on `PATH` as `julia`, `RATTLE` set to the Rattle checkout, and `TMPDIR` under
   `/var/tmp`. Expect it to pass. Not run by the follow-up.
2. **Optional, the plants through full builds:** `python3 tools/python/plant.py
   docs/frontier/reviews/02/plants-machine.json`. Its check is `nice -n 19 taskset -c 16-31 bazel build
   //crates/verne/eval --jobs=4`. Expect all 12 caught; the 9 with `caught_if` should be caught by their
   named goal. That is about 12 eval builds.
3. **The PR,** a draft against `rfc/base`. It waits until `rfc/base` is merged forward with `origin/main`
   (prepared locally, not pushed). That merge needs the user's yes, since `rfc/02` is rebased onto a newer
   `main`. The first two commits on `rfc/02` (`2ee7517`, `1e4997e`) are `rfc/base`'s docs commits,
   rebased; they drop out once `rfc/base` has `main`. The body is drafted beside the other sessions'
   hand-overs, as `02-pr-body.md`.
4. **Bringing `rfc/02` up to `main` at `8b1ec6a`** (in `rfc/base`'s merge `e457179`). `git merge-tree`
   finds two conflicts, both in tests that #969 and #992 moved into `Env::new().check(...)` with
   `expect_that_pure!`:
   - `eval/src/eval_ir_tests.rt`, the `StackOverflowError` test: keep `main`'s form. Inside it, replace the
     `join_with_stack` lines with `let (run, p) = run_program(10000000, &code(s, &[]), bodies);` and 02's
     comment ("One budget covers the run …").
   - `lower/src/lower_tests.rt`, `runs_definitions`: keep `main`'s form. Change the `spin` line's comment to
     02's: "A method that doesn't end uses up the run's one budget (#664, RFC 02): the run ends out of
     fuel."

   Every other file merges cleanly, `cli/src/lib.rt` included, which both changed. Then build and test
   `eval`, `lower` and `cli` again (step 1 covers it).

## Not verified

- The timings ran at a load average of 100–115 on 32 cores, pinned to one core. Their ratios are
  interleaved runs; the absolute times are not comparable with the review's (load 8–20).
- `Refine.antt`'s cold check was not timed alone, only inside `lower`'s 113 s.
- Item 1's nine spike plants were not rerun on `main`.

## Left

- **Item 5, streaming the trace.** Forecast after #864: 150–300 lines and three to five builds
  **[inferred]**. It waits for nothing. Under the 2^62 budget, a runaway program killed by hand prints
  nothing (measured), so this is the CLI's next step.
- **Item 6, `Unwinds`.** Forecast: under 150 changed lines and one or two `lower` builds **[inferred]**.
  It waits for nothing.
- **Eval's reproof is past 30 s** (73 s for a one-line edit, on the trial check). Where it would split is in
  the RFC's Experiment. Splitting a crate is the maintainer's call.

## Decisions

- **The user:** merging `rfc/base` forward, then the draft PR.
- **The maintainer** (the RFC's "Would become"): a design note and an epic placed before #664's fix and
  M8's roots; the CLI's 2^62 budget, shared with quick fix 05; and the room of 100,000.

## Cleanup

- The follow-up's local scratch folder (outside the repository) holds logs, drafts, the timing runs and the unproved
  binaries; delete it after the PR. `docs/frontier/reviews/02/timing/bin/` is ignored and can be deleted.
- The temporary base worktree was removed, after `bazel clean --expunge`. Bazel is shut down in this
  worktree.
- No backup refs were made by the follow-up (`refs/backup/review-rfc-02` is the review's).
