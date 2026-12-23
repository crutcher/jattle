# Review brief: RFC 05, Stage B: the spec of `<:` is an algorithm, and applied types come before M8

This brief is the whole prompt for a fresh Opus session that reviews RFC 05 critically. It needs nothing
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
  succeeds), that branch is yours; rename it with `git branch -m review/rfc-05`. Otherwise make one:
  `git worktree add ../review-rfc-05 -b review/rfc-05 scratch/frontier`.
  Your RFC is 05.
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
- Edit only your RFC (`docs/frontier/rfcs/05-stage-b-types.md`). Put experiment files under
  `docs/frontier/reviews/05/`, or, for changes to crates, in separate commits titled `spike: ...`, so the
  RFC edit can be taken alone. If another RFC, the index or a quick fix needs a change, say so in your
  RFC's "Related proposals" section; don't edit them.
- Commit on `review/rfc-05`, with messages that end
  `Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>`. Don't merge into `scratch/frontier`.
- Don't push, open pull requests, file issues, or comment anywhere on GitHub or JuliaLang. The
  maintainer decides what becomes public.
- Never write the user's email address into any file or message.

**Done means:** the verdict block at the top, the claims table at the bottom, the experiment run or
scoped, commits on `review/rfc-05`, and a final message that gives the branch, the last commit, the
verdict, and anything the maintainer has to decide.

## This RFC

### The file and its sources

- The RFC: `docs/frontier/rfcs/05-stage-b-types.md`.
- The research it draws on: `docs/frontier/research/types.md` (all of it). Probe scripts:
  `docs/frontier/research/probes/types/probe/*.jl`.
- The code: `crates/verne/types/` (`src/lib.rt`, `src/builtins.rt`, `specs/Sets.antt`,
  `specs/Atoms.antt`, `specs/Meet.antt`, `specs/Typeof.antt`, `lemmas/Atoms.antt`, `README.md`),
  `crates/verne/dispatch/specs/Lib.antt`, `crates/verne/eval/specs/Ambiguity.antt`,
  `tools/julia/difftest/specificity.jl`, `docs/SPEC.md` "Types and subtyping", `docs/design/types.md`,
  ADR 0001 and its cases 0004–0006.
- Julia: `src/subtype.c`, `src/jltypes.c`, `src/gf.c`, `test/specificity.jl` at `v1.14.0-rc1`.
- Issues (read with `gh issue view N`, read-only): #27, #28, #101, #541, #646, #652, #692.

### Claims to check first

1. **No declarative relation matches Julia.** Rerun the probe table in the RFC's Evidence section on
   1.14.0-rc1, and the random-type counts (322 intransitive triples in 706 types; 6 specificity
   3-cycles) with the scripts in `probes/types/probe/`. Does any declarative system in the literature
   (2018 rules, the PLDI 2024 stratified fragment, Chung's thesis) actually reproduce the triple?
2. **Subtyping is undecidable, and julia-sub leaves out distributivity, the diagonal rule and `Vararg`.**
   Check against the PLDI 2024 paper (https://doi.org/10.1145/3656421, extended version linked in
   `research/SOURCES.md`). Is the thesis's distributivity extension really "sound but incomplete"?
3. **The store breaks at M8.** Is `Vector{Any}` really the first item of #27, and would the
   `UnitRange{Int64}` workaround really spread into `builtins`, `Show`, `Layout`, `Order` and `Typeof`?
   Read `types/README.md:71` and grep for `UNITRANGE_INT64` and `ABSTRACTARRAY_INT64_1`.
4. **Identity is history-dependent** (`src/jltypes.c:1114-1141`, `typekey_eq`). Rerun the two `Ref`
   orders. Is it really deliberate (not a bug Julia would fix), so that copying it is right?
5. **Intersection over-approximates** (1.5% of 20,000 pairs), and Verne's `dispatch` never calls
   `intersect` (only `eval/specs/Ambiguity.antt` does). Confirm both.
6. **Conservative extension is achievable:** a transcription of `subtype.c` agrees with `is_sub` on
   closed types except the listed ADR cases. The RFC admits this isn't automatic. Is it plausible?

### Questions to press on

- **Is "written for clarity, not line for line" compatible with "observably Julia"?** A clear
  transcription that differs from `subtype.c` on one search order changes answers. What discipline keeps
  the two in step across 71 commits a year?
- **Who re-transcribes on a Julia bump,** and what does that cost against the declarative plan's cost?
  The RFC defers this to RFC 08.
- **Is `Apply` before M8 the cheapest path,** or could M8 ship `Vector{Any}` only, as one nominal type,
  and leave `Apply` to M9 at a small, bounded cost? Estimate both.
- **`apply_type` calls subtyping and can give up.** That makes type construction partial. What does
  that do to `typeof`, printing and the collector's layout, which today assume total interning?
- **Value parameters** (`Val{3}`, `Array{T,2}`) make `types` depend on `base` values. Is that a layering
  problem for the crate graph?
- **Missing alternative:** a declarative spec for the closed and stratified fragments plus a
  difftest-only contract (no transcription) for everything else. Is it cheaper and good enough?
- **The decide-by point.** Does M8 really need `Apply`, or only M8's later layers (`String`'s
  `AbstractString`, iteration types)?

### The experiment

Both spikes in the RFC fit in one session each; do the first, and the second if time allows.

1. **The Julia reference model** (no build needed): write a forall-exists model of `<:` over unions,
   bounded variables, invariant and covariant positions and the diagonal rule, as
   `tools/julia/difftest/specificity.jl` does for specificity. Difftest it against `<:` on random types
   (reuse the generators in `probes/types/probe/`). Report the disagreement rate, the model's size in
   lines, and which `subtype.c` features each class of disagreement needed. The RFC's bar (about 500
   lines, above 99.9%) is a suggestion; say whether the result supports transcription at M9's scale.
2. **`Apply` in the store** (needs a build): add `Apply` to `Node`, and only to `Sets.antt`'s
   membership and `Atoms.antt`'s `covers_node`, for closed invariant parameters, through `eqt` as
   `Type{T}` does. Report which lemmas fail and whether `teq`'s induction and `deep store` fuel survive.
   Put this in a `spike:` commit.

### Watch out for

- The Julia checkout is on branch `verne/1.14-patches`, four commits past the tag, one of them a patch
  to `subtype.c` for ADR case 0006. Read Julia at `v1.14.0-rc1`, and run probes with the release binary.
- The types report's PLDI gadget is a reconstruction (the paper's listing didn't extract). It overflows
  the stack on rc1, but check it is the paper's reduction before citing it as such.
- Random-type rates are over one hand-made universe; they aren't rates for real programs. Don't let the
  RFC present them as such.
- `docs/SPEC.md` line numbers drift; check at `7f00e9a`.
