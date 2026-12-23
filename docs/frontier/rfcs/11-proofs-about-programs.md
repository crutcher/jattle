# RFC 11: Proofs about Julia programs, and Verne's specs as a published semantics

> **Verdict: pending review.** Brief: [../reviews/11-proofs-about-programs.md](../reviews/11-proofs-about-programs.md).

*Scratch draft, 2026-12-23, against `main` at `7f00e9a`. Not a decision. Paths without a prefix are under
`crates/verne/`; line numbers at `7f00e9a`. Research behind it: the programs report (all of it), in
`docs/frontier/research/programs.md`. Horizon goal: SPEC.md's "Proofs about Julia programs (stretch)",
#101, #356.*

## Context

Verne is Julia 1.14's core, written in Rattle (a verified language that looks like Rust), with specs and
proofs in AnTT (a type theory that looks like Agda). One of its horizon goals (#101) is proofs about Julia
programs: a claim about what a Julia function computes, proved from Verne's semantics. A spike (#356,
open) asks whether two published calculi, Jules (type stability, OOPSLA 2021) and Juliette (world age,
OOPSLA 2020), can serve as specs for that goal.

Verne has three semantics. The program-logic question is which one proofs about programs reason on:

- **`eval_ir`** (`eval/specs/EvalIr.antt`), over the IR. SPEC says the meaning of a program is its IR.
- **`reval`** (`lower/specs/Reval.antt`), a functional big-step semantics with a clock over resolved
  source trees; `lower-refines` relates lowered code under `eval_ir` to it.
- **`eval`** (`eval/specs/Eval.antt`), the tree evaluator over `Expr`, covering M4 only.

Milestones involved (`docs/SPEC.md:244-256`): **M7** functions and dispatch (landing now, #740), **M8**
heap and arrays (#27), **M10** exceptions, `try`/`catch` (#29), **M11** modules and the prelude in Julia,
where `+` becomes a generic function (#30), **M12** metaprogramming (#31).

## Problem

The stretch goal is closer than SPEC suggests for loops and straight-line code, and further away for
functions.

- **Closer:** `lower-refines` already proves that lowered top-level code under `eval_ir` does what `reval`
  does, and `reval` is the kind of semantics a program logic can be built on without new theory.
- **Further:** it stops where Julia programs start. `reval` runs no method bodies, and the refinement
  theorem leaves out every definition form. Calls make each step's result depend on fuel, so segment
  lemmas need fuel monotonicity for callees, which `catch` will break unless aborts are separated from
  exceptions (see RFC 01 below).
- **Scale:** once M11 makes `+` a generic function written in Julia, a proof that unfolds dispatch at
  every arithmetic step won't scale, and a contract for `f` becomes silently false in a world where someone
  adds a more specific `+`.
- **Nobody else has a broad formal semantics of Julia,** and there is demonstrated demand for proofs about
  Julia code. Nothing in the tracker records a program logic, a contract language, or a plan to publish
  the specs.

## Evidence

**What exists.**

- `lower-refines` (`lower/proofs/Refine.antt:5038`) proves that for code `lower` produces from `r`,
  `eval_ir (k + f)` finishes with `reval`'s value, return or exception and process, for some `k` and all
  `f`, given `Supp` and three size bounds. *Rechecked.* `Refines` claims nothing when `reval`'s run is
  starved (`Refine.antt:5022-5026`, the `other` clause is `Unit`). *Rechecked.*
- `reval` is structural and big-step, with `Flow` for break, continue, return and starved; `while` is
  `while_r` (`lower/specs/Reval.antt:289`). *Rechecked.* That is the functional big-step style with a
  clock (Owens et al., ESOP 2016), so a program logic over it needs no new theory.
- `eval-mono`, fuel monotonicity, is proved for the tree evaluator only
  (`lower/proofs/EvalFuel.antt:182`). *Rechecked.* #346 is open for `eval_ir`.
- `lower/lemmas/` holds only `RunAt.antt`, and `lower-refines` lives in `lower/proofs/`, so no other
  crate can use it. *Rechecked (tree listing).*
- `lowers_as_evaluated` is a tested property on 2,000 generated programs, not a theorem
  (`lower/src/lower_tests.rt:678-685`, `Config { cases: 2000, seed: 1 }`). *Rechecked.*
- `docs/SPEC.md:156` still says lowering "is part of the definition and has no semantic theorem". *Rechecked.*

**Where it stops.**

- `Supp` is `⊥` for all five definition forms, "`reval` has no methods" (*rechecked*,
  `Refine.antt:4712-4716`).
- `eval/lemmas/Walk.antt` (running and composing IR segments) covers body-less runs only. *Programs report.*
- With bodies, `run_from_with r bs ci (suc f)` passes the remaining fuel to the callee
  (`eval/specs/EvalIr.antt:477`; `runner`'s comment at `:496-497`: "`f` steps: the caller's left (#664)").
  *Rechecked.* So a step's result depends on the fuel, and `walk`, which has no fuel argument, can't be
  generalized without fuel monotonicity for callees.
- `runner` allows `depth = 100000` nested calls (`eval/specs/EvalIr.antt:494`). *Rechecked.* Every contract
  about a function needs "at least d levels free".
- `lw.fuel = 2^60` (`lower/specs/Lower.antt:678`, `1152921504606846976`). *Rechecked.* So any claim through
  `lower-refines` is bounded by what `reval` does in 2^60 steps.
- Field access on a struct instance isn't in yet: `field_of` answers only tuples, and anything else is
  `thrown unsupported` (`eval/specs/Builtins.antt:761-766`). *Rechecked.* Jules's central example, a field
  of abstract declared type, is out until it is.

**Outside Verne** (programs report; unchecked for this draft).

- Miles Cranmer's *julia-in-lean* (announced 2026-10-25) hand-writes Lean models of Base functions line by
  line and has AI agents prove or refute docstring promises. It reports 8,838 properties (7,072 proven,
  745 refuted, 1,021 open) and 107 issues filed, against 1.13.2 and a 1.15-dev commit. Its README says
  the models can be wrong and that testing "does not establish" faithfulness: the weak link is
  model-to-Julia fidelity, which is what Verne has, a semantics from source bytes.
- No K, Coq, Isabelle or Lean semantics of Julia as a language was found: only subtyping (2018, 2024),
  Juliette, Jules, and a thesis (arXiv 2310.16866).
- The contract packages found (DesignByContract.jl, Spec.jl's `@pre`, ArgCheck.jl) are runtime checks.
  JET.jl finds errors; it doesn't verify.
- Wasm's community group adopted SpecTec in 2025 because hand-maintaining prose, formal rules and a Coq
  mechanization in parallel doubled the work.

## Proposal

### A program logic over `reval` (the near horizon)

1. `Returns cfg e s v s' := ∃k. ∀f ≥ k. reval f … = (value v, s')`, with triples over it, plus throwing
   and partial-correctness variants.
2. One proved rule per `Res` constructor. `while` takes an invariant and a decreasing measure. The rules
   are lemmas about `reval`, so their soundness is free.
3. Export `lower-refines` with a transfer lemma from `lower/lemmas/`, so a triple over `reval` gives a fact
   about `eval_ir`.
4. Contracts are stated against `(name, signature)` with a **resolution premise**: `Resolves p w "f"
   (Int64) body` (in world `w`, the table dispatches this call to this body). Add a world-frame lemma:
   dispatch in world `w` is unchanged by entries whose first world is after `w`. That is the useful
   analogue of Juliette's context-irrelevance lemmas, and it is provable now over `dispatch/specs`.
5. **Why resolution premises:** once M11 makes `+` a generic function in the prelude, a proof that unfolds
   dispatch for every arithmetic step won't scale. A contract for `f` is also silently false in a world
   where someone added a more specific `+`. So keep a proved "primitive on concrete types" lemma per
   builtin, and require the prelude to preserve it.
6. **Surface syntax:** a `VerneContracts.jl` with `@requires`, `@ensures`, `@invariant` and `@decreases`.
   They expand to no-ops or asserts under real Julia, and Verne reads them from the AST before lowering
   (no macro execution needed). Fix one rule early: contract arithmetic is over mathematical integers,
   with explicit conversion from `Int64`, since Julia's integers wrap. Running the contracts as assertions
   under reference Julia gives differential testing for free.
7. **Type stability later.** A *semantic* version of Jules's Def. 4.4 is statable over Verne today (every
   run on concrete argument types returns one type). Jules's soundness requirement becomes soundness of a
   small IR type checker, the same one RFC 10's stage 4 needs.

### A published semantics (the far horizon)

1. Name the artefact and its scope: "Verne Core, for Julia 1.14". Normative parts: `eval_ir` plus `lower`,
   types and dispatch. `reval` is the source-level presentation, justified by `lower-refines`.
2. Generate the document from the sources, never hand-copied (SpecTec's lesson). Per construct, show the
   AnTT clause, a sentence of prose, the conformance programs that exercise it, and the claim's status
   from the proof ledger.
3. Keep **intentional differences** (ADR 0001) and **modelling limits** (depth 100,000, `2^32` guards,
   fuel, interned handles in values) in separate lists. Gather the limits in one `WithinLimits`
   predicate, so theorems about programs carry one side condition, not many.
4. Tag a release per Julia minor version, with its conformance suite as part of it (RFC 08).
5. Engage in small pieces, not adoption requests (JuliaLang has no formal-spec process to plug into):
   - bug reports with reproducers, which `upstream-julia` already collects;
   - litmus suites for world age, scope and specificity, where the implementation is the only spec;
   - contact with the julia-in-lean author about using Verne as a differential oracle for hand models;
   - a paper once a theorem about a program exists.

## Alternatives

- **IR-level Hoare logic over `walk`.** It matches "the meaning is the IR", but invariants then name SSA
  slots and merge points, and proofs break whenever lowering changes.
- **Characteristic formulae** (CFML, CakeML CF). A generator proved sound once. Attractive after M8, when
  aliasing makes framing necessary, and more work now.
- **Iris-style separation logic.** Needs step-indexing and impredicativity, which AnTT may not support
  (unverified).
- **Per-program extraction to pure AnTT functions** (Aeneas-like). Pleasant for pure code; it ends at
  mutation.
- **Contracts plus SMT** (Creusot, Verus, Dafny). Verne has no SMT bridge; AnTT has `omega` and `grind`.
  Take their surface design, not their backend.
- **A clean declarative semantics beside the specs, proved equivalent.** The best reading experience, but
  it doubles maintenance. Worth it only for subtyping and dispatch, and RFC 05 says even there it's a
  theorem on fragments.

## Experiment

Two pieces; each fits in one session.

1. **The demonstrator.**

   ```julia
   let i = 0, s = 0
       while i < n
           i += 1
           s += i
       end
       s
   end
   ```

   Claim: for `n = w < 2^59`, `eval_ir` of the lowered code finishes with `w(w+1)/2 mod 2^64` for all fuel
   past some `k`. Prove it over `reval`'s `while_r` by an invariant, and transfer it by `lower-refines`.
   **Measure:** lines of proof (forecast 150–400), check time and memory, and whether `lower` of the program
   normalises in the kernel at all. Plant `s += i` before `i += 1` and see the proof fail.
   *Supports* the near-horizon plan if the proof closes in the forecast range with `lower` computed in the
   kernel, so claims can start from source bytes. *Refutes* that part if `lower` won't normalise; then
   claims start from a hand-written `Res`, with the source link only tested, and the RFC must say so.
2. **One rendered area:** `while`, `break` and `continue` through `lower` and `reval`, as a two-page
   document with its conformance programs linked, read by one Julia user. Measure how much AnTT can be
   shown verbatim. *Supports* the published-semantics plan if a Julia user can follow it without AnTT
   training.

## Decide by

**After RFC 04.** The program logic needs `reval` to run method bodies and `lower-refines` to cover
definitions, which RFC 04 proposes. Two small parts can go now: exporting `lower-refines` (a quick fix),
and the world-frame lemma over `dispatch/specs`. The cost of deciding late is that the horizon drifts out
of reach as the gap between `eval_ir` and `reval` widens with each milestone.

## Open questions

- Is a claim about `reval` plus `lower-refines` acceptable as "about the program", given that SPEC says
  the IR is the meaning?
- Who is the user: maintainers checking Base methods, or Julia programmers?
- Are partial-correctness claims wanted? The README's collatz terminates only conjecturally.
- Is publication a goal or a by-product? Under what name and licence?

## Related proposals

- **RFC 01, honest outcomes:** running out of fuel and "not supported" become aborts, not catchable
  exceptions. Fuel monotonicity for callees, which segment lemmas need, survives `catch` only with it.
- **RFC 04, one reference semantics:** names `eval_ir` the semantics, makes `reval` cover every form
  (method bodies included), and gates new `⊥` cases. This RFC starts after it.
- **RFC 05, Stage B types:** the spec of `<:` is an algorithm; a declarative presentation is only a
  theorem on fragments.
- **RFC 08, the fidelity charter:** a reference profile, four classes of observable, and version as data;
  a published semantics is tagged per Julia minor version through it.
- **RFC 10, a performance runway:** its stage 4 needs the same small IR type checker that semantic type
  stability needs.

## Would become

A horizon issue under #101 for the program logic, with the demonstrator as its first task; #356 narrowed
to the semantic type-stability statement; and a later issue for the rendered reference, once RFC 08's
versioning exists.
