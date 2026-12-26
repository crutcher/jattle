# Review brief: RFC 01, Honest outcomes: aborts aren't exceptions, type queries can give up, exceptions are values

This brief is the whole prompt for a fresh Opus session that reviews RFC 01 critically. It needs nothing
from the conversation that produced the drafts: the common instructions say how to set up and what done
means, and the section after them says what is specific to this RFC.

## Common instructions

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
  succeeds), that branch is yours; rename it with `git branch -m review/rfc-01`. Otherwise make one:
  `git worktree add ../review-rfc-01 -b review/rfc-01 scratch/frontier`.
  Your RFC is 01.
- Paths in the RFCs without a prefix are under `crates/verne/`. Line numbers are at `7f00e9a`, the
  commit `scratch/frontier` was cut from; `main` may have moved since. Check against `7f00e9a` (for
  example `git show 7f00e9a:crates/verne/eval/specs/Eval.antt | sed -n 340,355p`), and note anything that
  changed on `main` since.
- The reference Julia is `julia +1.14.0-rc1` (through juliaup). Plain `julia` is 1.12.6: never use it as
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
- Edit only your RFC (`docs/frontier/rfcs/01-honest-outcomes.md`). Put experiment files under
  `docs/frontier/reviews/01/`, or, for changes to crates, in separate commits titled `spike: ...`, so the
  RFC edit can be taken alone. If another RFC, the index or a quick fix needs a change, say so in your
  RFC's "Related proposals" section; don't edit them.
- Commit on `review/rfc-01`, with messages that end
  `Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>`. Don't merge into `scratch/frontier`.
- Don't push, open pull requests, file issues, or comment anywhere on GitHub or JuliaLang. The
  maintainer decides what becomes public.
- Never write the user's email address into any file or message.

**Done means:** the verdict block at the top, the claims table at the bottom, the experiment run or
scoped, commits on `review/rfc-01`, and a final message that gives the branch, the last commit, the
verdict, and anything the maintainer has to decide.

## This RFC

### The file and its sources

- The RFC: `docs/frontier/rfcs/01-honest-outcomes.md`.
- The research it draws on: `docs/frontier/research/control.md` (R1–R2), `programs.md` (R1),
  `types.md` (R1, §2.1). Probe: `docs/frontier/research/probes/types/probe/u.jl` (the PLDI 2024 gadget
  and a specificity cycle).
- The code: `crates/verne/base/specs/Lib.antt` (`Exception`, `Outcome`), `eval/specs/Monad.antt`,
  `eval/specs/Eval.antt`, `eval/specs/EvalIr.antt` (`runner`), `eval/src/eval_ir.rt` (`run_callee`),
  `lower/specs/Reval.antt`, `lower/proofs/EvalFuel.antt`, `dispatch/specs/Lib.antt` and
  `dispatch/lemmas/Dispatch.antt`, `cli/specs/Lib.antt` (`render_uncaught`), `docs/SPEC.md` (the
  refinement claim and "never with different behaviour").
- Issues (read with `gh issue view N`, read-only): #29 (M10), #28 (M9), #346 (fuel monotonicity), #664.

### Claims to check first

1. **`unsupported` and `exhausted` are `Exception`s** that a future `catch` would see
   (`base/specs/Lib.antt:95-125`), and the tree evaluator turns running out of fuel into
   `StackOverflowError` (`eval/specs/Eval.antt:349`). Also check `eval_ir`'s depth-zero case
   (`EvalIr.antt:500`) and `run_callee`'s `OutOfFuel → Exhausted` (`eval_ir.rt:625`).
2. **A catch-all `try` falsifies fuel monotonicity.** This is the RFC's central argument. Read
   `lower/proofs/EvalFuel.antt:1-3` and #346, and decide whether the argument holds as stated: with a
   handler that catches `exhausted`, does more fuel really change a finished outcome? Construct the
   counterexample concretely.
3. **SPEC.md's refinement claim** ("for some fuel `specs.eval` returns the same outcome") and "never with
   different behaviour" are what break. Find both sentences in `docs/SPEC.md` and check the RFC states
   them faithfully.
4. **Julia's subtyping is undecidable and Julia overflows on the gadget.** Rerun `probes/types/probe/u.jl`
   on 1.14.0-rc1. Is the gadget faithful to the PLDI 2024 paper's construction, or only a reconstruction
   that happens to overflow?
5. **`more_specific` negates `<:`,** so a false "no" from a budgeted `<:` could become "more specific".
   Read Verne's `more_specific` and Julia's `jl_type_morespecific` (`src/subtype.c` at the tag) and check
   whether that's literally true.
6. **The counts:** `is_sub`/`fast_sub`/`more_specific` on 216 lines of AnTT (the draft said 244; this
   revision recounted). Recount with your own pattern and say what it includes.

### Questions to press on

- **Is `aborted` really cheaper than a `catchable` flag?** Count both. The flag is a smaller change;
  the RFC claims no proof forces handlers to test it. Could a typed wrapper make the flag safe?
- **What does an abort do to `finally`?** Julia runs `finally` on `InterruptException`; Verne's abort
  runs none. Is "no `finally`" observable in a way that breaks "never different behaviour" (e.g. a
  `finally` that prints)? Is truncation (an abort stops output) already the stated semantics?
- **`Verdict` everywhere:** what does it cost the existing dispatch claims, and does a Stage A "never
  `gave_up`" lemma really discharge every existing use for free?
- **`raised Value` and `reify`:** is `reify` total over every `Exception` today, and what does it need
  from #740's structs?
- **Interaction with RFC 02:** if handlers live in a machine stack, does `aborted` need anything beyond
  "skip handlers"? Check that the two proposals compose.
- **The decide-by point.** Is "before M10's first layer" right, or does #346 (fuel monotonicity for
  `eval_ir`, open now) force the change earlier?

### The experiment

From the RFC, and it fits in one session:

1. In a scratch copy of `reval` (`lower/specs/Reval.antt`), add a toy `try_catch` node, state `mono` for
   it with today's `Outcome`, and show it fails with a concrete counterexample. Then add `aborted` and
   prove `mono`. Keep the scratch code under `docs/frontier/reviews/01/` or in a `spike:` commit. A
   standalone AnTT file checked with `antt` is enough; a full Bazel build isn't needed.
2. Count every match on `unsupported` and `exhausted`, and every `Outcome` split, in specs and proofs
   (`git grep` at `7f00e9a`). Report the count by crate.
3. If time allows: `Verdict` at `dispatch/specs/Lib.antt` only, over a total-wrapped `is_sub`, and the
   lines changed in `dispatch-runs`, `dispatch-none` and `dispatch-ambiguous` (needs a build).

What decides it: step 1 failing then passing supports the argument; step 2's count sizes the change; if
step 3 forces rewrites of the dispatch proofs, `Verdict` should wait for M9.

### Watch out for

- `main` may have moved past `7f00e9a` (M7 work is landing daily); check line numbers at `7f00e9a` and
  note drift.
- The local Julia checkout may be on another branch with patches to `subtype.c`; read Julia
  at the tag and run the release binary `julia +1.14.0-rc1` (through juliaup).
- The gadget prints a warning that program state "may be corrupted" after the overflow. Run it in a fresh
  process each time.
