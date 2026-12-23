# Reviews of the frontier RFCs

One review brief per RFC. Each brief is the whole prompt for one fresh Opus session: it repeats the
common instructions below, then adds what is specific to its RFC. A reviewer needs nothing else from the
conversation that produced the drafts.

| RFC | Brief | Decide by | Status (2026-12-23) |
|---|---|---|---|
| 01 Honest outcomes | [01-honest-outcomes.md](01-honest-outcomes.md) | before M10's first layer; `Verdict` before M9 | reviewed: **revise** (`review/rfc-01`, `c25bd72`) |
| 02 The machine | [02-the-machine.md](02-the-machine.md) | before M8 | reviewed: **revise** (`review/rfc-02`, `9eccaf2`) |
| 03 Heap and state interfaces | [03-heap-and-state-interfaces.md](03-heap-and-state-interfaces.md) | before M8 | reviewed: **revise** (`review/rfc-03`, `8899d6b`) |
| 04 Reference semantics and coverage | [04-reference-semantics-and-coverage.md](04-reference-semantics-and-coverage.md) | now | reviewed: **revise** (`review/rfc-04`, `63b44ed`) |
| 05 Stage B types | [05-stage-b-types.md](05-stage-b-types.md) | `Apply` before M8 | reviewed: **revise** (`review/rfc-05`, `238e347`) |
| 06 Inference as semantics | [06-inference-as-semantics.md](06-inference-as-semantics.md) | before M8's `collect` | reviewed: **revise** (`review/rfc-06`, `0fa1d6a`) |
| 07 Staged top level | [07-staged-top-level.md](07-staged-top-level.md) | `Name` now; staging before M11 | reviewed: **revise** (`review/rfc-07`, `30196fd`) |
| 08 Fidelity charter | [08-fidelity-charter.md](08-fidelity-charter.md) | #793 now; profile before M8's `sum` | reviewed: **revise** (`review/rfc-08`, `f83b167`) |
| 09 Foreign surface and text | [09-foreign-surface-and-text.md](09-foreign-surface-and-text.md) | `Char` now; the rest by M10 | reviewed: **revise** (`review/rfc-09`, `623b3b9`) |
| 10 Performance runway | [10-performance-runway.md](10-performance-runway.md) | stage 0 now | reviewed: **revise** (`review/rfc-10`, `3c1027f`) |
| 11 Proofs about programs | [11-proofs-about-programs.md](11-proofs-about-programs.md) | after 04 | reviewed: **revise** (`review/rfc-11`, `d5d11d1`) |

What each finished review leaves for the maintainer, and the work it didn't run, is collected in
[NEXT-STEPS.md](NEXT-STEPS.md).

## The layout every RFC follows

Each RFC stands alone: a reader who has seen nothing else on this branch can judge it.

1. **Verdict block** at the top. "Pending review" until a reviewer replaces it with *adopt*, *revise* or
   *drop*, the reasons, the date and the commit reviewed.
2. **Context.** What Verne is, the milestones involved, the parts of the code the RFC touches.
3. **Problem.** What goes wrong, and when.
4. **Evidence.** Each claim with a `file:line` at `7f00e9a`, or a Julia 1.14.0-rc1 snippet and its
   output. Each says whether it was rechecked for the draft or comes unchecked from a research report.
5. **Proposal.**
6. **Alternatives,** with why each loses.
7. **Experiment.** One session's work, with what result would support or refute the proposal.
8. **Decide by.** The milestone, why then, and the cost of deciding later.
9. **Open questions** for the maintainer.
10. **Related proposals,** each summarised in a line, so references to other RFCs need no lookup.
11. **Would become:** the issue, ADR or SPEC.md change it turns into if adopted.

## Common instructions for every review

*(Each brief repeats this section verbatim.)*

**What Verne is.** Verne (repo `crutcher/verne`) is Julia
1.14's core, written in Rattle (a verified language that looks like Rust) with specs and proofs in AnTT (a
cubical type theory that looks like Agda). Read `AGENTS.md` and `docs/SPEC.md` first. Milestones: M6
types, M7 functions and dispatch (landing now, as issue #740), M8 heap and arrays (the collector,
`Vector`, `String`), M9 parametric types, M10 exceptions and text (`try`/`catch`), M11 modules and the
CLI, M12 metaprogramming (`docs/SPEC.md:244-256`).

**What you are reviewing.** On 2026-12-23 nine research agents studied what will bite Verne far down the
roadmap, and their reports were combined into eleven scratch RFCs. No build or proof was run for them,
so every cost in them is a forecast. Your job is to find out whether this RFC is right, and to say so at
its top.

**Setup.**
- The drafts are on the local branch `scratch/frontier`, which is checked out in a worktree of
  its own. Don't check that branch out again and
  don't commit to it. Work on a branch of your own cut from it. If the session started you in a worktree
  whose branch was cut from `scratch/frontier` (`git merge-base --is-ancestor scratch/frontier HEAD`
  succeeds), that branch is yours; rename it with `git branch -m review/rfc-NN`. Otherwise make one:
  `git worktree add ../review-rfc-NN -b review/rfc-NN scratch/frontier`.
  NN is your RFC's number.
- Paths in the RFCs without a prefix are under `crates/verne/`. Line numbers are at `7f00e9a`, the
  commit `scratch/frontier` was cut from; `main` may have moved since. Check against `7f00e9a` (for
  example `git show 7f00e9a:crates/verne/eval/specs/Eval.antt | sed -n 340,355p`), and note anything that
  changed on `main` since.
- The reference Julia is `~/.juliaup/bin/julia +1.14.0-rc1`. Plain `julia` is 1.12.6: never use it as
  the reference. Julia's source is in a Julia checkout; read it at the tag
  (`git -C JULIA show v1.14.0-rc1:base/special/pow.jl`), since the checkout's branch
  carries other work. Don't change that checkout.
- The Rattle and AnTT skills, and the `verne` skill, say how to read and write `.rt` and `.antt` files.
  Load them before reading proofs. `docs/PITFALLS.md` lists what has cost a build cycle here.

**Builds.** Run one only if the experiment needs it. Keep 16 of the machine's 32 vCPUs clear: run Bazel
directly as `nice -n 19 taskset -c 16-31 bazel ...` (every review uses the same cores, so several running
at once still leave 0–15 clear), never through Slurm or `jx submit`, and run `bazel shutdown` when done,
since the server keeps the cap. In a worktree, Bazel finds Rattle only through a `user.bazelrc` holding
`common --override_module=rattle=RATTLE/rattle`, RATTLE being the absolute path of the Rattle checkout (`docs/TOOLCHAIN.md`). Run
anything longer than two minutes in the background.

**What to do.**
1. **Check every claim** in the RFC against the code at `7f00e9a` and against Julia 1.14.0-rc1. Record
   each in a table appended to the RFC, "Review: claims checked": the claim, *confirmed*, *wrong* or
   *partly*, and the evidence (a `file:line`, or the Julia snippet and its output).
2. **Find what is wrong or missing:** counterexamples, a cheaper alternative, hidden costs,
   interactions with other milestones, prior art the RFC missed, and whether the stated decide-by point is
   right.
3. **Run the RFC's experiment** if it fits in this session. Report what you measured, separately from
   what you forecast. If it doesn't fit, say what it would take, and run the part that does.
4. **Edit the RFC** so it is right: fix wrong claims, add what's missing, keep the layout above. If the
   experiment changed the argument, the Problem, Proposal and Decide-by sections say so.
5. **Write the verdict** at the top, replacing the "pending review" block:
   `> **Verdict: adopt | revise | drop.** <date>, Opus review of <commit>.` and three to six bullets of
   reasons. *Revise* names what must change before it can be adopted.

**Limits.**
- Edit only your RFC (`docs/frontier/rfcs/NN-*.md`). Put experiment files under
  `docs/frontier/reviews/NN/`, or, for changes to crates, in separate commits titled `spike: ...`, so the
  RFC edit can be taken alone. If another RFC, the index or a quick fix needs a change, say so in your
  RFC's "Related proposals" section; don't edit them.
- Commit on `review/rfc-NN`, with messages that end
  `Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>`. Don't merge into `scratch/frontier`.
- Don't push, open pull requests, file issues, or comment anywhere on GitHub or JuliaLang. The
  maintainer decides what becomes public.
- Never write the user's email address into any file or message.

**Done means:** the verdict block at the top, the claims table at the bottom, the experiment run or
scoped, commits on `review/rfc-NN`, and a final message that gives the branch, the last commit, the
verdict, and anything the maintainer has to decide.
