# Review brief: RFC 03, A heap that never collects in the spec, behind state interfaces

This brief is the whole prompt for a fresh Opus session that reviews RFC 03 critically. It needs nothing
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
  succeeds), that branch is yours; rename it with `git branch -m review/rfc-03`. Otherwise make one:
  `git worktree add ../review-rfc-03 -b review/rfc-03 scratch/frontier`.
  Your RFC is 03.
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
- Edit only your RFC (`docs/frontier/rfcs/03-heap-and-state-interfaces.md`). Put experiment files under
  `docs/frontier/reviews/03/`, or, for changes to crates, in separate commits titled `spike: ...`, so the
  RFC edit can be taken alone. If another RFC, the index or a quick fix needs a change, say so in your
  RFC's "Related proposals" section; don't edit them.
- Commit on `review/rfc-03`, with messages that end
  `Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>`. Don't merge into `scratch/frontier`.
- Don't push, open pull requests, file issues, or comment anywhere on GitHub or JuliaLang. The
  maintainer decides what becomes public.
- Never write the user's email address into any file or message.

**Done means:** the verdict block at the top, the claims table at the bottom, the experiment run or
scoped, commits on `review/rfc-03`, and a final message that gives the branch, the last commit, the
verdict, and anything the maintainer has to decide.

## This RFC

### The file and its sources

- The RFC: `docs/frontier/rfcs/03-heap-and-state-interfaces.md`.
- The research it draws on: `docs/frontier/research/heap.md` (all), `proofeng.md` (R2, R4, P1),
  `perf.md` (R1, R3, P2), `programs.md` (R4–R5). Probes: `docs/frontier/research/probes/heap/jl/*.jl`,
  `probes/perf/copy_*.jl`. Papers: `docs/frontier/research/SOURCES.md` (CakeML's GC, CertiGC, Myreen).
- The code: `docs/SPEC.md:198-205` (heap claims), `crates/verne/eval/specs/Process.antt`,
  `eval/specs/EvalIr.antt` (`apply`), `eval/src/eval_ir.rt` (contracts), `lower/proofs/Refine.antt`
  (`Agree`, `Matches`), `types/lemmas/Stable.antt`, `docs/PITFALLS.md:89-91` (`keeps`), the Rattle skill's
  advice on `abbrev pub` (`skills/rattle/SKILL.md` in the Rattle checkout).
- Issues (read-only): #27 (M8 epic), #352 (dispatch cache), #353 (backends), #744 (strings), #804.

### Claims to check first

1. **SPEC.md's claim 3 makes collection a change of the model,** and that forces a reachable-part
   relation through every evaluator theorem. Read `docs/SPEC.md:198-205` closely: is the RFC's reading
   the only one? Could claim 3 be read as "the model is unchanged" already?
2. **Contracts are exact equalities** (`eval_ir.rt:313-315` and the rest) and `Agree` is process equality
   (`Refine.antt:100-103`).
3. **The barrier counts:** 1,758 `abbrev pub`, 77 `unfoldable pub`, 6 plain `pub` in
   `crates/verne/*/specs/*.antt`; `find`, `assign`, `define_const`, `set_defs`, `set_globals`, `emit`
   are `abbrev` in `Process.antt`. Recount.
4. **Widenings rippled:** bd629e2 changed 17 files, 087f6c5 changed 21 (`git show --stat`). How many
   of those were proof files, and how many edits were mechanical?
5. **`apply` observes interning** (`EvalIr.antt:207-216`): the grown type store is part of the result,
   so a cache that skips interning isn't equal to the spec.
6. **A Rattle `ghost` field can carry a data witness that the `Model` impl projects.** The RFC marks this
   unverified and decision 1 depends on it. Find out from Rattle's docs and examples whether it holds.

### Questions to press on

- **Is "never collects" sound for the claims that matter?** A spec heap that only grows can't express
  `OutOfMemoryError` timing or finalizers; is anything Julia-observable lost besides `WeakRef` and
  finalizers (e.g. `objectid` reuse, `GC.gc()` effects, `Base.summarysize`)?
- **Does the implementation's ghost copy cost memory or proof time** that makes the scheme impractical
  at scale? Ghost state is erased at run time, but the proofs carry it.
- **Interfaces with laws versus Rattle's tactic.** PITFALLS records opacity leaving 249 goals. Why should
  laws modules fare better? Is there a Rattle feature (rewrite rules, `simp` sets) that decides it?
- **`reval` allocates exactly where the IR does:** is that achievable once lowering introduces `Core.Box`
  and temporaries, or will it force `reval` to mirror lowering's choices so closely that it stops being
  a source-level semantics?
- **`agrees` up to a store embedding:** is this a congruence the backends can actually prove? Compare
  with CompCert's memory injections.
- **What's missing:** arrays of unboxed bits (`Vector{Float64}`) and their layout, `String` as bytes
  (#744), `Symbol` interning, and concurrency (none today). Does `Memory` of `Option Value` handle them?
- **The decide-by point.** Is "before M8's first layer" right, or could the interface rule land now
  (independent of the heap) and the heap model at M8?

### The experiment

The RFC has three one-session spikes. Do spike 1, and spike 3 if time allows; spike 2 needs Rattle
expertise and may be scoped instead.

1. **The barrier, measured** (needs builds). Make `find`, `assign`, `define_const` and `set_globals`
   `unfoldable`, add the laws the errors ask for, rebuild `eval` and `lower`, and record the failing
   goals, the lines to fix them, and step counts before and after. Then add a dummy field to `Process` on
   both branches and compare the changed lines. Put the code in `spike:` commits.
2. **The ghost heap** (standalone crate in a scratch directory): `alloc`, `load`, `store`, `collect` with
   a ghost full sequence; does `collect` prove `store.new ≡ store.old` under `never_panics`?
3. **The observation question:** change only `spec.apply` to drop the interned call tuple from the
   resulting store, and count the proofs that break.

What decides it: spike 1's dummy-field diff dropping sharply behind a fix-up of a few hundred lines
supports the interface rule; the tactic failing to use the laws refutes it (then draft a minimal
`upstream-rattle` reproduction in the RFC, without filing it). Spike 2 failing refutes decision 1.

### Watch out for

- `Process.antt` and `Refine.antt` change with each #740 layer; check at `7f00e9a`.
- A full rebuild of `lower` is slow; time a baseline first, and follow the build rules.
- "abbrev pub" counts depend on the pattern (indented definitions, `pub` inside `mod`); state yours.
