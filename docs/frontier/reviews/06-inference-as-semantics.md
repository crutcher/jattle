# Review brief: RFC 06, Inference is part of the semantics: a specified partial function that refuses what it can't answer

This brief is the whole prompt for a fresh Opus session that reviews RFC 06 critically. It needs nothing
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
  succeeds), that branch is yours; rename it with `git branch -m review/rfc-06`. Otherwise make one:
  `git worktree add ../review-rfc-06 -b review/rfc-06 scratch/frontier`.
  Your RFC is 06.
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
- Edit only your RFC (`docs/frontier/rfcs/06-inference-as-semantics.md`). Put experiment files under
  `docs/frontier/reviews/06/`, or, for changes to crates, in separate commits titled `spike: ...`, so the
  RFC edit can be taken alone. If another RFC, the index or a quick fix needs a change, say so in your
  RFC's "Related proposals" section; don't edit them.
- Commit on `review/rfc-06`, with messages that end
  `Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>`. Don't merge into `scratch/frontier`.
- Don't push, open pull requests, file issues, or comment anywhere on GitHub or JuliaLang. The
  maintainer decides what becomes public.
- Never write the user's email address into any file or message.

**Done means:** the verdict block at the top, the claims table at the bottom, the experiment run or
scoped, commits on `review/rfc-06`, and a final message that gives the branch, the last commit, the
verdict, and anything the maintainer has to decide.

## This RFC

### The file and its sources

- The RFC: `docs/frontier/rfcs/06-inference-as-semantics.md`.
- The research it draws on: `docs/frontier/research/base.md` §2.1, R1 and P1. Probe scripts:
  `docs/frontier/research/probes/base/inf.jl`, `inf2.jl`, `inf3.jl`.
- Julia at `v1.14.0-rc1`: `base/array.jl` (`@default_eltype`, `_collect`, `grow_to!`),
  `base/broadcast.jl`, `base/accumulate.jl`, `base/promotion.jl` (`promote_op` and its docstring),
  `base/reducedim.jl`, `base/slicearray.jl`, `Compiler/src/Compiler.jl`, `Compiler/src/types.jl`,
  `Compiler/src/typeinfer.jl` (`return_type`).
- Verne: `docs/SPEC.md` (the interpreter section and the "never with different behaviour" rule at
  lines 266-267), `crates/verne/base/specs/Lib.antt` (today's `Exception`, including `unsupported`).
- Issues (read-only): #27 (M8), #103 (the survey that first flagged this), #344 (idea 9, a `tfunc`
  column), #350 (the builtins table).

### Claims to check first

1. **The printed outputs.** Rerun every row of the Evidence table on 1.14.0-rc1, under the default mode
   and `--compile=min`. Add rows that probe the edges the RFC asserts: the fourth-method flip
   (`max_methods = 3`), a union split past 4, tuple depth past 3, and an empty broadcast.
2. **Non-empty results depend on inference too.** `accumulate` is the RFC's one example. Find any
   others (`cumsum`, `cumprod`, `reducedim`, `eachslice`, `map!`), with a printed difference.
3. **Exactness needs Julia's tables.** Is it true that a user function's answer can match Julia only when
   the whole call graph's tables match? Find a counterexample where a user function calls `+` and the
   answer still matches with Verne's small prelude, or confirm none.
4. **`return_type` runs in the caller's world** (`Compiler/src/typeinfer.jl:2748-2768`). Write a probe
   where an old-world frame and a new-world frame give different element types for the same empty
   `map`, or show it can't happen.
5. **Base consults inference only at the listed sites.** Grep for `_return_type`, `promote_op`,
   `@default_eltype` and `return_type` in `base/` at the tag; list anything the RFC missed.

### Questions to press on

- **Is refusal really acceptable for M8?** How common are empty comprehensions with non-trivial `f` in
  the conformance corpus and in the kind of programs M8 targets? If refusal makes M8's arrays unusable,
  the RFC's stage 0 is wrong.
- **Is stage 1 worth building at all,** given that its exactness is limited to functions whose tables
  match Julia's? Compare with going straight from refusal to stage 2.
- **`tfunc` rows in #350's table** make each builtin's inference rule part of the spec. Who checks them
  against Julia's `tfuncs.jl`, and on each version bump?
- **Missing alternative:** record Julia's answers as data (a table of `(callee, argtypes) → eltype` taken
  from the reference) for the prelude's own functions. Is that a cheaper exact fragment?
- **The decide-by point:** is M8's first collection layer the right gate, or does the first `map` over a
  possibly empty input already appear in M7 (#740)?
- **What does `Verdict` from RFC 05 do here?** If subtyping gives up inside inference, `infer` must
  return `none`. Is that stated?

### The experiment

Fits in one session, no build. Write the probe corpus: the RFC's table plus about 100 generated cases
(empty `map` and comprehensions over small user functions with one to four methods, branches, tuples,
builtins, a recursive call). Record Julia's printed element type for each. Then answer each by the
stage 1 rules, by hand or with a small Julia model of the rules. Report how many stage 1 answers, and
whether any answer differs from Julia. A difference refutes stage 1 as written; a small share answered
argues for refusal until stage 2. Put the corpus and the model under `docs/frontier/reviews/06/`.

### Watch out for

- Plain `julia` is 1.12.6, whose inference differs; use `julia +1.14.0-rc1` (through juliaup).
- Probe in a fresh process each time: defining methods in the same session changes the answers (that is
  the point of the fourth-method row).
- `Base.return_types` and `Base.infer_return_type` can differ from what `collect` prints, because Base
  applies `promote_typejoin_union` after inference. Compare printed outputs.
- The Julia checkout is on another branch; read the source at the tag.
