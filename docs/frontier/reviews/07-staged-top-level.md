# Review brief: RFC 07, A staged top level: expansion is evaluation, and names carry scope layers

This brief is the whole prompt for a fresh Opus session that reviews RFC 07 critically. It needs nothing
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
  succeeds), that branch is yours; rename it with `git branch -m review/rfc-07`. Otherwise make one:
  `git worktree add ../review-rfc-07 -b review/rfc-07 scratch/frontier`.
  Your RFC is 07.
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
- Edit only your RFC (`docs/frontier/rfcs/07-staged-top-level.md`). Put experiment files under
  `docs/frontier/reviews/07/`, or, for changes to crates, in separate commits titled `spike: ...`, so the
  RFC edit can be taken alone. If another RFC, the index or a quick fix needs a change, say so in your
  RFC's "Related proposals" section; don't edit them.
- Commit on `review/rfc-07`, with messages that end
  `Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>`. Don't merge into `scratch/frontier`.
- Don't push, open pull requests, file issues, or comment anywhere on GitHub or JuliaLang. The
  maintainer decides what becomes public.
- Never write the user's email address into any file or message.

**Done means:** the verdict block at the top, the claims table at the bottom, the experiment run or
scoped, commits on `review/rfc-07`, and a final message that gives the branch, the last commit, the
verdict, and anything the maintainer has to decide.

## This RFC

### The file and its sources

- The RFC: `docs/frontier/rfcs/07-staged-top-level.md`.
- The research it draws on: `docs/frontier/research/base.md` §2.2–2.5, R2, R4, R5, P2, P3, and
  `docs/frontier/research/proofeng.md` P2 item 4. Probe scripts: `docs/frontier/research/probes/base/`
  (`cnt.jl`, `cnt2.jl`, `cnt3.jl` count statements and macros; `g.jl` is the `@generated` probe;
  `gen.py` regenerates the load-shaped programs `d*.jl`, `m*.jl`, `n*.jl`).
- Verne: `crates/verne/lower/specs/` (`Desugar`, `Scopes`, `Lower`, `Reval`, `Run`),
  `crates/verne/lower/proofs/`, `crates/verne/lower/BUILD.bazel`, `crates/verne/eval/src/process.rt`,
  `docs/SPEC.md` "Lowering" (lines 153-162), `docs/design/world-age.md`.
- Julia at `v1.14.0-rc1`: `base/syntax.jl`, `JuliaLowering/src/macro_expansion.jl`,
  `JuliaLowering/src/eval.jl`, `JuliaLowering/src/runtime.jl` (`lower_generated_code`), `src/method.c`,
  `base/Base_compiler.jl`, `base/Base.jl`, `base/multidimensional.jl`, `base/expr.jl`.
- Issues (read-only): #31 (M12), #30 (M11), #101, #102 (names JuliaLowering's `ScopeLayer` as the
  hygiene model), #103 (the bootstrap survey), #243 (T4 benchmarks).

### Claims to check first

1. **Base needs macros early:** 1,525 macro calls, 41 distinct, in `boot.jl` plus the
   `Base_compiler.jl` closure. Rerun `probes/base/cnt2.jl`, ideally against a clean checkout of the tag
   (it reads a Julia checkout's `base/`, which may be on another branch). Check how many of the calls are
   `@doc`, which a prelude could drop, and whether the rest really need general macros.
2. **Names are byte lists throughout `lower/specs`.** Separate variable names from type and function
   names among the `List ℕ` uses, and count the proofs in `lower/proofs/` that pattern-match on names.
   That is the real size of the late change.
3. **Expansion is evaluation:** a macro body can print, define globals and throw. Confirm on 1.14.0-rc1,
   and confirm that JuliaLowering fixes one world per lowering (`macro_expansion.jl:5,9,264`).
4. **`if @generated` takes the `else` branch under `--compile=min` and `--compile=no`.** Rerun
   `probes/base/g.jl` in all three modes. Is there any optionally generated method in Base whose two
   branches differ observably?
5. **Fully generated methods block non-scalar indexing** (`multidimensional.jl:1032,1071`). Trace one
   call (`A[1:2, :]` on a `Matrix`) to confirm it reaches them.
6. **Upstream Base boots under flisp lowering** (`Base_compiler.jl:416`, `Base.jl:333-334`). Find at
   least one concrete difference between flisp lowering and JuliaLowering that Base's code depends on, or
   report that none was found in a bounded search.

### Questions to press on

- **Is `abbrev Name` worth doing now** if M12 is far off? The answer depends on claim 2's count; the RFC
  asserts urgency without it.
- **The program claim "`run_program` refines `specs.run`"** replaces a total, pure `lower` claim with a
  fuel-bounded one. What does that do to the existing `lower-refines` theorem and to RFC 04's coverage
  plan?
- **An abstract "expand" parameter with laws:** what laws, concretely? Can they be stated without the
  evaluator's state, and do they survive `@eval` inside a macro?
- **Layer chains vs. scope sets:** is Julia's chain really enough for everything JuliaLowering does
  (`adopt_scope`, the comment at `base/syntax.jl:12-18`)?
- **The snapshot claims** (`decode (encode p) = some p`, running `Q` from the image equals `P; Q`): is
  "given `P`'s trace is empty" the right side condition, and what about world counters and RNG state?
- **The decide-by points:** is "`Name` now" right while #740 is mid-flight, or would it collide with
  #740's layers?

### The experiment

Both spikes fit in one session each.

1. **The `Name` abbreviation** (needs a build of `lower`): introduce `abbrev Name` in `lower/specs`, then
   make it a record with a unit second field, and count the proofs that break. Put it in `spike:`
   commits. If a build doesn't fit, do the count by reading: list every proof that destructs or compares
   a name.
2. **Load-shaped benchmarks** (needs the `verne` binary; build it with the capped command if
   `bazel-bin/crates/verne/cli/verne/verne` is missing or stale): generate files shaped like slice A
   (about 3,000 statements, about 6,000 methods, skewed table sizes) with `probes/base/gen.py` as a
   starting point, and split time into parse, lower and define. Report whether load cost is a problem,
   and where.

### Watch out for

- The base report cited `macro_expansion.jl:115` for `_invoke_in_world(ctx.world, …)`; at the tag it is
  line 264. Check every Julia line at the tag.
- The base report's timings were single runs on a binary not checked against HEAD, on a loaded machine.
  Rerun before relying on them.
- `lower` already depends on `eval` in Bazel (`lower/BUILD.bazel:15`), so "no cycle" is a design
  question, not a build one.
- Some `List ℕ` uses in `Desugar.antt` are type names (`tname`, `tcurly`); don't count them as variable
  names.
