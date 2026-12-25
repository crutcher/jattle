# Review brief: RFC 04, One reference semantics, and refinement that keeps up with the language

This brief is the whole prompt for a fresh Opus session that reviews RFC 04 critically. It needs nothing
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
  succeeds), that branch is yours; rename it with `git branch -m review/rfc-04`. Otherwise make one:
  `git worktree add ../review-rfc-04 -b review/rfc-04 scratch/frontier`.
  Your RFC is 04.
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
- Edit only your RFC (`docs/frontier/rfcs/04-reference-semantics-and-coverage.md`). Put experiment files under
  `docs/frontier/reviews/04/`, or, for changes to crates, in separate commits titled `spike: ...`, so the
  RFC edit can be taken alone. If another RFC, the index or a quick fix needs a change, say so in your
  RFC's "Related proposals" section; don't edit them.
- Commit on `review/rfc-04`, with messages that end
  `Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>`. Don't merge into `scratch/frontier`.
- Don't push, open pull requests, file issues, or comment anywhere on GitHub or JuliaLang. The
  maintainer decides what becomes public.
- Never write the user's email address into any file or message.

**Done means:** the verdict block at the top, the claims table at the bottom, the experiment run or
scoped, commits on `review/rfc-04`, and a final message that gives the branch, the last commit, the
verdict, and anything the maintainer has to decide.

## This RFC

### The file and its sources

- The RFC: `docs/frontier/rfcs/04-reference-semantics-and-coverage.md`.
- The research it draws on: `docs/frontier/research/proofeng.md` (R1, P3), `programs.md` (§1, R2),
  `heap.md` (P3).
- The code: `crates/verne/lower/proofs/Refine.antt` (`Supp`, `lower-refines`), `lower/proofs/Front.antt`
  (`StmtOk`, `program-lowers`), `lower/specs/Reval.antt`, `lower/lemmas/RunAt.antt`,
  `lower/README.md` (its theorem section), `docs/SPEC.md` (Lowering, around line 156), `docs/PROOFS.md`
  (row `stack.lowering`), `tools/python/proof_ledger.py`.
- Issues (read-only): #656 (closed; cited by the `⊥` comment), #336, #804, #346.
- Related quick-fix drafts: `docs/frontier/quick-fixes/01-spec-lowering-theorem.md`,
  `02-proofs-ledger-stack-lowering.md`, `13-export-lower-refines.md`.

### Claims to check first

1. **`Supp` is `⊥` for the five definition forms** (`Refine.antt:4711-4716`), and `lower-refines`
   (`:5038`) takes `Supp` as a premise. Does anything else (another theorem, a test) cover definitions?
2. **`program-lowers` covers only M4** (`Front.antt:1974` and `:2205`).
3. **`docs/SPEC.md:155-157` contradicts the proofs,** and `docs/PROOFS.md:12` reads as full coverage.
4. **The debt is untracked:** the comment cites #656, which is closed. Search open issues for any that
   track definitions in `lower-refines` (`gh issue list --search`, read-only).
5. **Only `lemmas/` are importable,** and `lower/lemmas/` has only `RunAt.antt`. Confirm the import rule
   from `AGENTS.md` and the Bazel rules.
6. **"Every M8–M12 form will land in `eval_ir` first and join the `⊥` list."** Is that the pattern so far?
   Check how M6/M7 forms landed (#740's layers) and whether any extended `reval` in the same PR.

### Questions to press on

- **Which semantics is the reference?** SPEC.md says the IR. Is that the right choice for a reader, given
  that `reval` is closer to source? What would it take to make `reval` the reference instead, and why
  does the RFC reject it?
- **Is the tree evaluator worth keeping?** If frozen at M4, what still depends on it (tests, the CLI,
  `program-lowers`)?
- **Per-form price.** The RFC's experiment prices one declaration. Is `r_type_decl` representative, or
  is `r_method` (which needs calls) a different order of cost? How does RFC 02's stack change the price?
- **The gate.** Would a gate that blocks milestones slow #740 unacceptably? Is a ledger column (visible,
  non-blocking) the better first step?
- **Translation validation** for macro expansion: is it compatible with SPEC.md's claims, or a weaker
  claim that needs saying in SPEC.md?
- **The decide-by point.** "Now" for the ADR and the SPEC fix is uncontroversial; is it also right for
  `reval` running method bodies, given M7 is mid-flight?

### The experiment

From the RFC, and it should fit in one session with builds:

Cover `r_type_decl` (`abstract type`) in `lower-refines`: add the `reval` clause and the node lemma,
remove the `⊥`, and count the lines and the check time. Then estimate `r_method` and calls, with and
without RFC 02's stack. Put the code in `spike:` commits on your branch.

What decides it: `r_type_decl` closing in a few hundred lines or fewer supports making coverage a gated,
milestone-sized task; thousands of lines suggest the simulation framework (#804) first and a
non-blocking ledger column.

### Watch out for

- `Refine.antt` is over 5,000 lines; a re-check is slow. Time a baseline first, run it in the background,
  and follow the build rules (`nice -n 19 taskset -c 16-31`, then `bazel shutdown`).
- `main` moves with #740's layers; `Supp`'s line numbers may drift. Check at `7f00e9a`.
- Quick fixes 01, 02 and 13 overlap this RFC; check them, but leave those files alone and record any
  correction in the RFC's "Related proposals".
