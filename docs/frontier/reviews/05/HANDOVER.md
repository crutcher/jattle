# RFC 05: hand-over

*2026-12-24.* The phase without builds, follow-up items 3 and 4, is done, and so is item 7, the times. The decisions, the open questions and the next
items are in [the RFC](../../rfcs/05-stage-b-types.md). This page adds what is needed to check, push and continue.

## State

- **Branch:** `rfc/05`, with `rfc/base` merged at `e457179` (`main` at `8b1ec6a`). On GitHub since 2026-12-24, as a
  branch: no presubmit was run on it, and it has no PR.
- **On it:** the RFC, and this folder: the model, its tests, three notes and their results
  ([README.md](README.md)). No file outside `docs/frontier/` changes.
- **Proved:** nothing. This phase measured.

## Final checks

1. **A presubmit has nothing of this branch to test,** since it changes no code. On 2026-12-24 the user said to skip
   it for this branch.
2. **To check the numbers,** run any part again, from this folder, as
   `nice -n 19 taskset -c 16-31 julia +1.14.0-rc1 -O1 --startup-file=no <command>`. Each takes about a minute on a
   quiet machine:

   | Command | Expected |
   |---|---|
   | `heldout/cases.jl` | 38 queries. rc1 is wrong on 31, the model equals rc1 on all, and the spec is right on 21 of the 31, copies 7 and gives up on 3 |
   | `realtypes.jl sigs 3/10` | `bad=0`, `envbad=0`, `proposed=0` |
   | `difftest.jl wide:3` | 490,000 pairs, 0 disagreements |
   | `calltest.jl 1 2500` | no `runs_spec_no_wrong`, no `below_only_spec_yes` |
   | `new-bugs.jl`, on any Julia from 1.10 | the row of that version in [results-phase2.txt](results-phase2.txt) |

3. **A draft PR** into `rfc/base`, when the user asks for one. Its body is drafted beside the others.
4. **Refresh #947 and #920** from the cards (`meta.py --issue 05`, `meta.py --issue`).

## What was run

Everything is in [results-phase2.txt](results-phase2.txt), from the `model.jl` of this branch. On rc1 the model differs
from Julia on 0 of 3,917,780 real pairs, 220,991 queries of Julia's tests and 4,418,436 random pairs, and on 0 of the
static parameters compared. The same corpora ran on two patched builds.

An independent review of the draft (2026-12-24) had 27 findings. Four changed the spec: more copies of a repeated element,
*type leaf* copied, *identity* decided for plain types too, and bounds that nothing satisfies refused only when the answer
depends on them. The others corrected the text.

**Filed** on 2026-12-24, at the user's word: the fifteen bug candidates of [new-bugs.md](new-bugs.md), as #1137 to #1151,
with an overview on #245, and comments with new forms on #540, #579 and #598. Every example in them was run on rc1.

**The patched build with twelve fixes** (1.14.0-rc1.12) differs from the one measured (1.14.0-rc1.11) in `x^n` only. Its
`src/` is the same, and the 38 held-out queries get the same answers.

## Not verified

- **Not proved:** that `2k` copies of a repeated element are enough (proposal 3). `valuetest.jl` found no counterexample
  in 480,000 pairs.
- **A sample only:** the oracle's verdicts. A "wrong yes" there means that a small pool of types has no witness.
- **By reading only:** the lines of `subtype.c`, `jltypes.c` and `gf.c`, though each cause agrees with a switch of the
  model that turns the answer round.
- **Not in the model:** #944's rule for static parameters (follow-up item 8), and intersection.
- **Moving:** the second patched build, Julia's master with the later fixes, is rebuilt often. Its numbers are for
  1.15.0-DEV.1423 (`682ce0da68`).

## Left

| Item | Forecast | Waits for |
|---|---|---|
| 1. Closed instances as declarations | one to two sessions with builds **[inferred]** | nothing |
| 2. Spike: `Apply` in `Node` | one to two sessions with builds | item 1's base, quick fix 14 |
| 5. A slice of the Rattle transcription | one session with builds **[inferred]** | nothing |
| 6. The oracle, in the types difftest | half a session **[inferred]** | nothing |
| 8. The finished patched build, and #944's rule | an hour or two **[inferred]** | that build |
| 9. Specificity with type variables, in the model | about 400 lines **[inferred]** | nothing |
| 10. The certificate's checker, proved | none yet | item 2 |

The order, and why, is in the RFC under "How tractable this is".

## Decisions

For the maintainer. The RFC gives a suggestion for each.

1. The eleven new cases of ADR 0001, and the three that extend 0004, 0005 and 0006 (proposal 5). Their
   `upstream-julia` issues are filed.
2. Two choices that ADR 0001 leaves open: copying *type leaf*, the one known wrong yes, and refusing bounds that nothing
   satisfies.
3. The SPEC.md amendment and #28's checklist (proposal 1).

## Cleanup

- The session's scratch folder has the raw outputs, about 34 jobs for each corpus, and a private copy of the first
  patched build. The tracker names it. Nothing on the branch needs it.
- The worktree can go once nothing more is planned on the branch. No Bazel server ran in it.
