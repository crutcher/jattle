# RFC 11: Proofs about Julia programs, and Verne's specs as a published semantics

> **Verdict: revise.** 2026-12-23, Opus review of `7f00e9a` (remote `main` checked up to `70af947`).
> - **The near horizon holds for loops: the demonstrator closes from source bytes.** The sum loop is
>   proved for every `n < 2^59` in 192 lines (86 of them the proof proper), checked in about a second.
>   The front end, `lower`, `reval` and `eval_ir` all compute on it in the kernel by `refl`, and the RFC's
>   planted bug is refused. Files: `docs/frontier/reviews/11/`.
> - **"About the program" is narrower than the draft said, and the RFC now says so.** The theorem covers
>   one top-level statement, run by `eval_ir` without method bodies, in a process that already holds `n`.
>   A program's statements from its first definition on run by `eval_ir_in`, and no theorem covers them.
>   `reval` runs resolved trees, not source. Following RFC 04's review, the reference is
>   `specs.run_program`.
> - **Exporting `lower-refines` is not a quick fix.** `lemmas/` can't import `proofs/`, so the proof has
>   to move (about 5,500 lines), best with #795's split. Quick fix 13 can't work as written. What can go
>   now is the frame lemmas, proved here. Entries born later don't change dispatch (72 lines). A grown
>   store and more declarations don't either, provided `is_sub` and `more_specific` answer as before on
>   old handles (104 lines). That premise is a `types` theorem, still to prove: forecast 800–1,400 lines,
>   stuck on type equality in a grown store.
> - **Contract arithmetic must expand to `BigInt` when run under Julia.** Otherwise "differential testing
>   for free" passes false contracts. For `n = 2^32`, Julia's `Int64` check `2r == n(n+1)` holds, but the
>   claim over the integers is false.
> - **A published "Verne Core, for Julia 1.14" needs a fidelity gate as well as a generator.** Rendering
>   `while`, `break` and `continue` (39 of its 127 lines are verbatim AnTT) found that both semantics drop
>   1.14's labelled jumps without an error. `while true; break _ 42; end` is `nothing` in Verne and `42` in
>   Julia, and no list of limits records it. Quick fix 15 drafts the issue. No Julia user has read the
>   rendering yet.

*Scratch draft, 2026-12-23, against `main` at `7f00e9a`. Not a decision. Paths without a prefix are under
`crates/verne/`; line numbers at `7f00e9a`. Research behind it: the programs report (all of it), in
`docs/frontier/research/programs.md`. Horizon goal: SPEC.md's "Proofs about Julia programs (stretch)",
#101, #356. Reviewed 2026-12-23: see the verdict above and the claims table at the end.*

## Context

Verne is Julia 1.14's core, written in Rattle (a verified language that looks like Rust), with specs and
proofs in AnTT (a type theory that looks like Agda). One of its horizon goals (#101) is proofs about Julia
programs: a claim about what a Julia function computes, proved from Verne's semantics. A spike (#356,
open) asks whether two published calculi, Jules (type stability, OOPSLA 2021) and Juliette (world age,
OOPSLA 2020), can serve as specs for that goal.

Verne has three semantics. The program-logic question is which one proofs about programs reason on:

- **`eval_ir`** (`eval/specs/EvalIr.antt`), over the IR. SPEC says the meaning of a program is its IR.
  A whole program is `specs.run_program` (`lower/specs/Run.antt:139`): each top-level statement
  lowered and run by `eval_ir`, and from the first definition on by `eval_ir_in`, with method bodies.
- **`reval`** (`lower/specs/Reval.antt`), a functional big-step semantics with a clock over resolved
  trees (after desugaring and scope resolution); `lower-refines` relates lowered code under `eval_ir` to
  it, one statement at a time.
- **`eval`** (`eval/specs/Eval.antt`), the tree evaluator over `Expr`, covering M4 only.

Milestones involved (`docs/SPEC.md:244-256`): **M7** functions and dispatch (landing now, #740), **M8**
heap and arrays (#27), **M10** exceptions, `try`/`catch` (#29), **M11** modules and the prelude in Julia,
where `+` becomes a generic function (#30), **M12** metaprogramming (#31).

## Problem

The stretch goal is closer than SPEC suggests for loops and straight-line code, and further away for
functions.

- **Closer:** `lower-refines` already proves that a lowered top-level statement under `eval_ir` does what
  `reval` does, and `reval` is the kind of semantics a program logic can be built on without new theory.
  This review measured it: a loop's invariant proof over `reval`, carried to `eval_ir`, is 86 lines.
- **Further:** it stops where Julia programs start. `reval` runs no method bodies, and the refinement
  theorem leaves out every definition form. Worse, a program's statements from its first definition on
  run by `eval_ir_in`, which no theorem relates to `eval_ir` (RFC 04's review). Calls make each step's
  result depend on fuel, so segment lemmas need fuel monotonicity for callees, which `catch` will break
  unless aborts are separated from exceptions (see RFC 01 below).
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
  starved, breaks or continues (`Refine.antt:5022-5026`, the `other` clause is `Unit`). *Rechecked.* Its
  run starts from a fresh frame with every local undefined, by `eval_ir` without method bodies.
- `reval` is structural and big-step, with `Flow` for break, continue, return and starved; `while` is
  `while_r` (`lower/specs/Reval.antt:289`). *Rechecked.* That is the functional big-step style with a
  clock (Owens et al., ESOP 2016), so a program logic over it needs no new theory. *Measured:* the
  demonstrator's invariant is one induction over `while_r` (`docs/frontier/reviews/11/Demo.antt:217`).
- The front end and `lower` compute in the kernel. Lexing and parsing the demonstrator's 81 bytes,
  then building, desugaring, resolving, lowering and running it, each go by `refl`, given one `unfolding`
  line of helpers the specs mark opaque (`Demo.antt:45`, `:152`). *Measured.* So claims can start from
  source bytes.
- `eval-mono`, fuel monotonicity, is proved for the tree evaluator only
  (`lower/proofs/EvalFuel.antt:182`). *Rechecked.* #346 is open for `eval_ir`.
- `lower/lemmas/` holds only `RunAt.antt`, and `lower-refines` lives in `lower/proofs/`, so no other
  crate can use it. *Rechecked (tree listing).* `lemmas/` are checked with the specs and can't import
  `proofs/`, so making it usable means moving it with what it uses: `Refine.antt` (5,078 lines),
  `RevalLen.antt` (390) and `init-other` from `proofs/Reval.antt`.
- `lowers_as_evaluated` is a tested property on 2,000 generated programs, not a theorem
  (`lower/src/lower_tests.rt:678-685`, `Config { cases: 2000, seed: 1 }`, after `check_kept` on its kept
  cases). *Rechecked.* Its generator draws unlabelled jumps only (`:481-534`).
- `docs/SPEC.md:156` still says lowering "is part of the definition and has no semantic theorem". *Rechecked.*

**Where it stops.**

- `Supp` is `⊥` for the four definition forms and for `new`, "`reval` has no methods" (*rechecked*,
  `Refine.antt:4711-4716`).
- `eval/lemmas/Walk.antt` (running and composing IR segments) covers body-less runs only. *Rechecked:*
  `walk` steps by `step`, not `step_with`.
- With bodies, `run_from_with r bs ci (suc f)` passes the remaining fuel to the callee
  (`eval/specs/EvalIr.antt:477`; `runner`'s comment at `:496-497`: "`f` steps: the caller's left (#664)").
  *Rechecked.* So a step's result depends on the fuel, and `walk`, which has no fuel argument, can't be
  generalized without fuel monotonicity for callees.
- `runner` allows `depth = 100000` nested calls (`eval/specs/EvalIr.antt:494`). *Rechecked.* Every contract
  about a function needs "at least d levels free".
- `lw.fuel = 2^60` (`lower/specs/Lower.antt:678`, `1152921504606846976`). *Rechecked.* So any claim through
  `lower-refines` is bounded by what `reval` does in 2^60 steps. In the demonstrator `while_r` gets
  `2^60 - 5` iterations, so its bound `n < 2^59` is safe; `2^61` is refused.
- Field access on a struct instance wasn't in at `7f00e9a`: `field_of` answers only tuples, and anything
  else is `thrown unsupported` (`eval/specs/Builtins.antt:761-766`). *Rechecked.* Since #815 (`23a6c5d`,
  on `main` after `7f00e9a`), `p.x` reads a struct's field by `getproperty`; `getfield` by position is
  still tuples only. Jules's central example, a field of abstract declared type, can now be read.
- Julia 1.14's labelled `break name [value]` and `continue name` (NEWS, #60481) parse (#366), but both
  `reval` and `lower` ignore a jump's arguments (`Reval.antt:277`, `Lower.antt:421-425`): Verne runs
  `while true; break _ 42; end` to `nothing` and `while true; break blk 42; end` to `nothing`, where Julia
  gives `42` and a syntax error. *Measured* in the kernel (`Demo.antt:306-328`) and against
  `julia +1.14.0-rc1`. No issue tracks it.

**Outside Verne** (programs report; rechecked on 2026-12-23 against the sources' current pages).

- Miles Cranmer's *julia-in-lean* (announced 2026-10-25) hand-writes Lean models of Base functions line by
  line and has AI agents prove or refute promises from docstrings, the manual or obvious invariants. Its
  README, as of a 2026-11-07 commit, reports 8,838 properties (7,072 proven, 745 refuted, 1,021 open) and
  107 issues filed, against 1.13.2 and a 1.15-dev commit; the count has moved a lot (910, then 9,798, then
  6,452, then 8,838), and the announcement gave about 400 bugs, 75 filed. Its README says "The model is
  hand-written, so it can be wrong" and that differential testing "does not establish" faithfulness, and
  some of the 107 rest on model counterexamples not reproduced in Julia: the weak link is model-to-Julia
  fidelity, which is what Verne has, a semantics from source bytes.
- No K, Coq, Isabelle or Lean semantics of Julia as a language was found: only subtyping (Zappa Nardelli
  et al., OOPSLA 2018, with a Coq proof of a later algorithm at ECOOP 2019; Belyakova et al., PLDI 2024),
  Juliette (with a PLT Redex model), Jules, and Benjamin Chung's thesis, *A Type System for Julia*
  (arXiv 2310.16866).
- The contract packages found (DesignByContract.jl, Spec.jl's `@pre`, ArgCheck.jl) are runtime checks.
  JET.jl finds errors; it doesn't verify. *Not rechecked.*
- Wasm's community group adopted SpecTec in 2025 because writing the prose and the formal rules by hand
  doubled the work, with the Coq mechanization a further burden.

## Proposal

### A program logic over `reval` (the near horizon)

1. `Returns cfg e s v s' := ∃k. ∀f ≥ k. reval f … = (value v, s')`, with triples over it, plus throwing
   and partial-correctness variants.
2. One proved rule per `Res` constructor. `while` takes an invariant and a decreasing measure. The rules
   are lemmas about `reval`, so their soundness is free.
3. Make `lower-refines` importable by moving it, with `RevalLen` and `init-other`, into a `lemmas/`
   directory: best the new crate's in #795's split, since a re-export from `lower/lemmas/` can't import
   `proofs/`. Then a triple over `reval` gives a fact about `eval_ir`. The transfer itself is one `subst`
   along the triple (`Demo.antt:276-280`). The work per program is `Supp`, a nested tuple that mirrors
   the tree: give it a decision procedure (`Supp` is decidable on a concrete tree) proved sound, so that a
   program discharges it by `refl`. The size premises already follow by computation.
4. Contracts are stated against `(name, signature)` with a **resolution premise**: `Resolves p w "f"
   (Int64) body` (in world `w`, the table dispatches this call to this body). Add a world-frame lemma:
   dispatch in world `w` is unchanged by entries whose first world is after `w`. That is the useful
   analogue of Juliette's context-irrelevance lemmas. *Proved in this review* over `dispatch/specs` for
   tables (`docs/frontier/reviews/11/WorldFrame.antt`, 72 lines); it belongs in `dispatch/lemmas/`.
   Defining a method also grows the type store (`sig_of` interns its signature) and a function's
   declarations, so contracts need a second frame lemma. *Proved in this review*, its dispatch half
   (`StoreFrame.antt`, 104 lines): `dispatch` reads the store and the declarations only through `is_sub`
   and `more_specific` on the call's type and the entries' signatures, so it is unchanged when those
   agree on old handles (`store-frame`; with `world-frame`, `define-frame`). Of that agreement,
   `SameBelow`, the nominal part is proved too (`nominal-append`). *Forecast*, the rest, in
   `types/lemmas/`: `is_sub` under more declarations, about 200–250 lines, with no blocker found;
   `is_sub` under a bigger store, about 300–500, which needs a `teq-ext` lemma, because type equality
   changes when the store grows; `more_specific`, about 300–600.
5. **Why resolution premises:** once M11 makes `+` a generic function in the prelude, a proof that unfolds
   dispatch for every arithmetic step won't scale. A contract for `f` is also silently false in a world
   where someone added a more specific `+`. So keep a proved "primitive on concrete types" lemma per
   builtin, and require the prelude to preserve it. Until M11 the same side condition is about Main:
   `read_global` falls back to Base's builtin when Main doesn't bind the name (`EvalIr.antt:85-89`), so a
   statement-level claim needs "Main binds none of the names it calls, or imports them". The
   demonstrator meets it trivially (its process holds only `n`); after M11 it becomes a resolution premise.
6. **Surface syntax:** a `VerneContracts.jl` with `@requires`, `@ensures`, `@invariant` and `@decreases`.
   They expand to no-ops or asserts under real Julia, and Verne reads them from the AST before lowering
   (no macro execution needed; `ast`'s `Expr` is generic over heads, so a macro call is already one).
   Fix one rule early: contract arithmetic is over mathematical integers, with explicit conversion from
   `Int64`, since Julia's integers wrap. **The assertion expansion must then compute in `BigInt`**
   (each integer operand through `big`): with Julia's own `Int64` arithmetic, `2r == n(n+1)` holds for the
   sum loop at `n = 2^32` although it is false over the integers. With that expansion, running the
   contracts under reference Julia gives differential testing, at the cost of `BigInt` arithmetic in
   checked runs.
7. **Type stability later.** A *semantic* version of Jules's Def. 4.4 is statable over Verne today (every
   run on concrete argument types returns one type). Jules's soundness requirement becomes soundness of a
   small IR type checker, the same one RFC 10's stage 4 needs.

### A published semantics (the far horizon)

1. Name the artefact and its scope: "Verne Core, for Julia 1.14". Normative part: `specs.run_program`,
   that is `lower` and `eval_ir` (with `eval_ir_in` from the first definition), types and dispatch, as RFC
   04's review proposes. `reval` is a presentation of resolved trees, justified by `lower-refines` for
   linearizing only; desugaring and scope resolution are definitions, not theorems, so the document should
   not call `reval` source level.
2. Generate the document from the sources, never hand-copied (SpecTec's lesson). Per construct, show the
   AnTT clause, a sentence of prose, the conformance programs that exercise it, and the claim's status
   from the proof ledger. *Measured* on one area by hand (`docs/frontier/reviews/11/while-break-continue.md`):
   39 of 127 lines are AnTT shown verbatim, and they need a page on reading AnTT (`cond`, `elim`, `.0`,
   records, `Res`) before them.
3. Keep **intentional differences** (ADR 0001) and **modelling limits** (depth 100,000, `2^32` guards,
   fuel, interned handles in values) in separate lists. Gather the limits in one `WithinLimits`
   predicate, so theorems about programs carry one side condition, not many. **Add a fidelity gate:**
   every form the parser accepts is modelled, refused as `unsupported`, or listed. Lists alone missed
   1.14's labelled jumps, which both semantics run wrong without a word; only a differential test with
   them found it.
4. Tag a release per Julia minor version, with its conformance suite as part of it (RFC 08).
5. Engage in small pieces, not adoption requests (JuliaLang has no formal-spec process to plug into; an
   RFD on representing proofs, JuliaLang/julia#49273, was closed as not planned in 2023):
   - bug reports with reproducers, which `upstream-julia` already collects;
   - litmus suites for world age, scope and specificity, where the implementation is the only spec;
   - contact with the julia-in-lean author about using Verne as a differential oracle for hand models;
   - a paper once a theorem about a program exists.

## Alternatives

- **IR-level Hoare logic over `walk`.** It matches "the meaning is the IR", but invariants then name SSA
  slots and merge points, and proofs break whenever lowering changes.
- **Reachability logic** (K; Stefănescu et al., OOPSLA 2016). One language-independent proof system,
  sound for any operational semantics, so it would reason over `eval_ir` directly with no `reval`. It
  needs a small-step semantics and coinductive circularities, and Verne's specs are fuelled big-step
  functions. The per-constructor rules of item 2 are the same idea specialized to `reval`, at less cost.
- **Characteristic formulae** (CFML, Charguéraud, ICFP 2011; CakeML CF, Guéneau et al., ESOP 2017). A
  generator proved sound once. Attractive after M8, when aliasing makes framing necessary, and more work
  now.
- **Iris-style separation logic.** Needs step-indexing and impredicativity, and AnTT has no impredicative
  sort (`rattle/antt/docs/kernel/core.md:47`).
- **Per-program extraction to pure AnTT functions** (Aeneas-like). Pleasant for pure code; it ends at
  mutation.
- **Contracts plus SMT** (Creusot, Verus, Dafny). Verne has no SMT bridge; AnTT has `omega` and `grind`.
  Take their surface design, not their backend.
- **A clean declarative semantics beside the specs, proved equivalent.** The best reading experience, but
  it doubles maintenance. Worth it only for subtyping and dispatch, and RFC 05 says even there it's a
  theorem on fragments.

## Experiment

Two pieces; each fits in one session. Both ran in this review; files in `docs/frontier/reviews/11/`.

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

   **Result (measured): supports.** `demo-closed` (`Demo.antt:283`) proves the claim. The file is 192
   non-blank, non-comment lines: 38 header and parse, 68 from the parse to `lower`, 62 for the loop, 24
   for `Supp` and the transfer. The proof proper is 86 lines. It adds about 1 s of wall time and peaks
   near 1 GB (most of it the crate's). `lower` and the whole front end normalise in the kernel. The
   planted bug is refused (`from-bytes` computes 45, not 55, and 13 claims fail), as are five more. Two
   costs the draft didn't foresee: `grind` on a `k < lw.top` fact overflows the checker's stack (named
   lemmas avoid it), and `Supp` is written by hand. The scope is one statement, run by `eval_ir` without
   method bodies, in a process where Main holds only `n`. *Forecast:* a `for` loop or a two-statement
   program needs RFC 04's program-level theorem first; a function needs `reval` to run bodies.
2. **One rendered area:** `while`, `break` and `continue` through `lower` and `reval`, as a two-page
   document with its conformance programs linked, read by one Julia user. Measure how much AnTT can be
   shown verbatim. *Supports* the published-semantics plan if a Julia user can follow it without AnTT
   training.

   **Result (measured, partly):** written by hand in about an hour. 39 of its 127 lines are verbatim
   AnTT, from three files, and it needs a page on reading AnTT first. Two conformance programs exercise the
   area (`run/control_flow.jl`, `run/loops.jl`). Its comparison with Julia 1.14 found the labelled-jump
   gap above. *Not done:* no Julia user has read it, so the deciding measure is still open.

Also run in this review, for Proposal item 4: the frame lemmas, checked as modules of dispatch's proofs
(`check_worldframe.sh`). *Measured:* `world-frame` (72 lines, 1.8–2.8 s); `store-frame`, `define-frame`
and `nominal-append` (104 lines, 0.9 s with the first cached). Five planted bugs across the two files
were refused. *Forecast:* `SameBelow` in `types`, 800–1,400 lines (README beside the files).

## Decide by

**After RFC 04**, for the program logic: it needs `reval` to run method bodies, `lower-refines` to cover
definitions, and a bridge from `eval_ir` to `eval_ir_in`, which RFC 04 (as revised by its review)
proposes. One part can go now: the frame lemmas proved here (`world-frame`, `store-frame`,
`define-frame`, `nominal-append`), into `dispatch/lemmas/`, with `SameBelow` in `types` as their open
premise. Exporting
`lower-refines` is a move of about 5,500 lines into a `lemmas/` directory. It is independent of the ADR's
wording but not of RFC 04, since it is RFC 04's item 6, and it fits #795's split. Do it there, not as a
quick fix. Separately, and whatever the verdict, Julia 1.14's labelled jumps should be modelled or refused
as `unsupported` (quick fix 15); today Verne silently runs them wrong. The cost of deciding late is that the horizon
drifts out of reach as the gap between `eval_ir` and `reval` widens with each milestone.

## Open questions

- Is a claim about `reval` plus `lower-refines` acceptable as "about the program", given that SPEC says
  the IR is the meaning? Today it is about one statement, not a program.
- Who is the user: maintainers checking Base methods, or Julia programmers?
- Are partial-correctness claims wanted? The README's collatz terminates only conjecturally.
- Is publication a goal or a by-product? Under what name and licence?
- Should `Supp` get a decision procedure now, before programs larger than the demonstrator need it?

## Related proposals

- **RFC 01, honest outcomes:** running out of fuel and "not supported" become aborts, not catchable
  exceptions. Fuel monotonicity for callees, which segment lemmas need, survives `catch` only with it.
- **RFC 04, one reference semantics:** names `eval_ir` the semantics, makes `reval` cover every form
  (method bodies included), and gates new `⊥` cases. This RFC starts after it. Its review (branch
  `review/rfc-04`) changes what this RFC can rely on: the reference is `specs.run_program`; no theorem
  covers statements after a program's first definition (`eval_ir_in`); `reval` is not source level; the
  bridge lemma and a program-level theorem fit during M7, `reval` with bodies after RFC 02's machine and
  #664. Its item 6 is this RFC's export.
- **Quick fix 13** (export `lower-refines`): "Keep the proof where it is" can't work, since `lemmas/`
  can't import `proofs/`. Correct it to a move, with #795's split, as RFC 04's review also says.
  **Quick fixes 01 and 02** overstate the coverage, per RFC 04's review.
- **RFC 05, Stage B types:** the spec of `<:` is an algorithm; a declarative presentation is only a
  theorem on fragments.
- **RFC 08, the fidelity charter:** a reference profile, four classes of observable, and version as data;
  a published semantics is tagged per Julia minor version through it. The labelled-jump gap is the kind
  of difference its reference profile should catch.
- **RFC 10, a performance runway:** its stage 4 needs the same small IR type checker that semantic type
  stability needs.
- **Quick fix 15** (draft on this branch, not filed): `reval` and `lower` drop a jump's label and value
  (`break _ 42`, `break blk 42`, `continue blk`); model them, or refuse them as `unsupported`. The quick
  fixes' README still lists thirteen and needs its row.

## Would become

A horizon issue under #101 for the program logic, with the demonstrator as its first task (done in
`docs/frontier/reviews/11/Demo.antt`, to move into a crate once `lower-refines` is importable); a PR
putting the frame lemmas in `dispatch/lemmas/`, and an issue for `SameBelow` in `types`; #356 narrowed
to the semantic type-stability statement; quick fix 15 filed for labelled jumps; and a later issue for
the rendered reference, once RFC 08's versioning exists.

## Follow-up work

This RFC is complete when the demonstrator checks on current `main`, both frame lemmas are proved in
`dispatch/lemmas/` with `SameBelow` proved rather than assumed, and a Julia user has read the rendered
area; the program logic itself waits for RFC 04.

1. [ ] **Recheck the demonstrator on current `main`.** #740's layers changed what `Demo.antt` computes
   through: `Process` gained `heap` (`eval/specs/Process.antt`), `Supp` changed shape and `r_new` gained
   an argument (`lower/proofs/Refine.antt`), and `lower/specs/Lower.antt`, `Desugar.antt` and `Reval.antt`
   changed. Port `docs/frontier/reviews/11/Demo.antt` and `check_demo.sh` to the starting commit. It stays
   a module of `lower/proofs/` checked by the script, with no crate change. If quick fix 15 has landed,
   the probes `qf15-a` to `qf15-c` and the loop probes take its answers.
   - Starts from: `Demo.antt` and `check_demo.sh` (review commits `8090103`, `c169bee`, `b88da19`); no
     `spike:` commits.
   - Forecast: **[inferred]** under 30 lines changed; one build of `//crates/verne/lower:lower.dev`, then
     script runs. The review measured about 1 s added and 1 GB peak.
   - **Done when:** `check_demo.sh` passes at the starting commit, `demo-closed` proves the claim as
     stated, the RFC's planted bug (`s += i` before `i += 1`) is refused again, and the RFC states the new
     line count, time and memory.
2. [ ] **Land both frame lemmas in `dispatch/lemmas/`.** Move `WorldFrame.antt` (`world-frame`, 72 lines)
   and `StoreFrame.antt` (`store-frame`, `define-frame`, `nominal-append`, 104 lines) from
   `docs/frontier/reviews/11/` into `dispatch/lemmas/`, list them in `dispatch/specs/Lemmas.antt`, and
   import `Later` and `world-frame` from the new module instead of `Rattle.dispatch.crate.proofs.WorldFrame`.
   `SameBelow` stays a premise in this step. `dispatch` is unchanged on `main` since `7f00e9a`.
   - Starts from: `WorldFrame.antt` and `StoreFrame.antt` (review commits `c169bee`, `d5d11d1`); no
     `spike:` commits.
   - Forecast: the 176 proved lines, with new imports; one or two builds.
   - **Done when:** `bazel build //crates/verne/dispatch` proves them, the review's five planted bugs (two in
     `WorldFrame.antt`, three in `StoreFrame.antt`) are refused again, and `dispatch/PROOFS.md` and
     `dispatch/README.md` list the new claims.
3. [ ] **`SameBelow` under more declarations.** Prove that appending declarations to a well-formed,
   declared store with `DeclsOk` leaves `is_sub` (`types/specs/Atoms.antt:310`) alone on old handles. The
   review found no blocker: `atoms` doesn't read the declarations, and `cover` reads them only through
   `nominal_le`, which `nominal-append` covers. It needs an "atoms name only old declarations" lemma,
   mirroring `BelowBy` (`types/lemmas/Fuel.antt:29`), and a `covers_node` congruence.
   - Starts from: `nominal-append` in `StoreFrame.antt` (item 2).
   - Forecast: the RFC forecasts 200–250 lines.
   - **Done when:** `bazel build //crates/verne/types` proves it, with a planted bug refused (for example,
     agreement claimed for a declaration index at the old length).
4. [ ] **`teq-ext`, then `SameBelow` under a bigger store.** Prove that `teq` (`types/specs/Atoms.antt:304`)
   gives the same answers on old handles when the store grows by a `Prefix` (`types/lemmas/Stable.antt:88`),
   by strong induction on handles with `trans-below` (`types/lemmas/Equal.antt:134`). Then prove `is_sub`
   unchanged on old handles through `is_sub-sound`, `is_sub-complete` (`types/lemmas/Equal.antt:158-166`)
   and `mem-ext` (`types/lemmas/Stable.antt:252`). The direct route fails because the store's length sets
   the step budgets (`length store`, `deep store`) and the `Vararg` split bound (`bound store`), so the
   old types' atoms change.
   - Starts from: nothing on the branch.
   - Forecast: the RFC forecasts 300–500 lines, and the review found this part stuck on `teq-ext`.
   - **Done when:** `bazel build //crates/verne/types` proves `teq-ext` and the bigger-store half, with a
     planted bug refused for each.
5. [ ] **`SameBelow` for `more_specific`.** `term`, `od` and `ms` (`types/specs/Specific.antt:36`, `:358`,
   `:320`) run on `fuel store = 4 * deep store` and call `is_sub`. Prove fuel stability and that lookups stay
   below the old prefix, then combine with items 3 and 4.
   - Starts from: nothing on the branch.
   - Forecast: the RFC forecasts 300–600 lines.
   - **Done when:** `bazel build //crates/verne/types` proves it, with a planted bug refused.
6. [ ] **`define-frame` with no open premise.** From items 3–5, prove `SameBelow s d s' d' (length s)`
   whenever `s` is a `Prefix` of `s'` and `d` a prefix of `d'`, both stores well-formed and declared, with
   `DeclsOk`. Restate `define-frame` in `dispatch/lemmas/StoreFrame.antt` with those premises in place of
   `SameBelow`. **[inferred]** That `define_defs` and `declare_defs` (`eval/specs/Define.antt:43-70`) meet
   these premises is the next lemma, in `eval`, and isn't scoped here.
   - Starts from: items 2–5.
   - Forecast: **[inferred]** 50–100 lines. Items 3–6 together: the RFC forecasts 800–1,400 lines.
   - **Done when:** `bazel build //crates/verne/dispatch` proves the restated `define-frame`,
     `types/PROOFS.md` and `dispatch/PROOFS.md` list the new claims as proved, a planted bug (a store that
     isn't a prefix) is refused, and the RFC states the measured lines against the forecast.
7. [ ] **(Optional) A decision procedure for `Supp`.** Proposal item 3: `Supp` is decidable on a concrete
   tree. Write one with a soundness proof in a new file under `lower/proofs/`, so that the demonstrator's
   hand-written `Supp` goes by `refl`. This answers the open question of whether to do it now.
   - Starts from: nothing on the branch.
   - Forecast: **[inferred]** 100–250 lines; the RFC gives none.
   - **Done when:** `bazel build //crates/verne/lower` proves its soundness, `Demo.antt` uses it by `refl`,
     and a planted bug (the procedure accepting a `⊥` form) is refused.
8. [ ] **One Julia user reads the rendered area.** Not an agent's work. Experiment 2's deciding measure is
   whether a Julia user can follow `docs/frontier/reviews/11/while-break-continue.md` without AnTT training.
   - Starts from: `while-break-continue.md` (review commit `c169bee`).
   - Forecast: about an hour of a reader's time.
   - **Done when:** the RFC records whether the reader followed it, and where they stopped.

**Depends on:** nothing for items 1–8. Quick fix 15, if it lands first, changes only the answers of
`Demo.antt`'s probes. Quick fix 13, RFC 04's item 6 and #795's split are needed only to move the
demonstrator into a crate, which this work leaves out. Quick fix 14 changes `dispatch/src/lib.rt` and
`types/src/`, not `dispatch/specs/Lib.antt`, so the frame lemmas don't wait for it. The program logic
(Proposal items 1–3), a `for` loop or a two-statement program wait for RFC 04's follow-up (`reval` with
bodies, the bridge lemma, the program-level theorem). **[inferred]** Parametric types, next on `main`,
may change `types/specs/Atoms.antt` or `Specific.antt` while items 3–6 are in progress.

**Touches:** `dispatch`: new `dispatch/lemmas/WorldFrame.antt` and `dispatch/lemmas/StoreFrame.antt`,
`dispatch/specs/Lemmas.antt`, `dispatch/PROOFS.md`, `dispatch/README.md`. `types`: a new file in
`types/lemmas/` (**[inferred]** name, such as `Grow.antt`), `types/specs/Lemmas.antt`, `types/PROOFS.md`,
`types/README.md`; no change to `types/specs/*.antt` or `types/src/`. `lower` (item 7 only): a new file in
`lower/proofs/` and `lower/proofs/Lib.antt`; no change to `Refine.antt`. Docs: `docs/frontier/reviews/11/`
(`Demo.antt`, `check_demo.sh`, `check_worldframe.sh`, `README.md`) and this RFC.

## Review: claims checked

Checked 2026-12-23 against `7f00e9a` and `julia +1.14.0-rc1` unless the row says otherwise. Paths as in the
RFC; `Demo.antt`, `WorldFrame.antt` and `while-break-continue.md` are in `docs/frontier/reviews/11/`.

| # | Claim | Verdict | Evidence |
|---|---|---|---|
| 1 | Three semantics, `eval_ir`, `reval`, `eval`, at the paths given; `eval` covers M4 only. | confirmed | `eval/specs/EvalIr.antt`, `lower/specs/Reval.antt`, `eval/specs/Eval.antt:1` ("The definitional interpreter of M4 (#286)"). |
| 2 | SPEC says the meaning of a program is its IR. | confirmed | `docs/SPEC.md:155-156`. |
| 3 | `reval` is over "resolved source trees". | partly | Over `Res`, after `desugar` and `sc.resolve` (`Demo.antt:64-65`); RFC 04's review: not source level. Reworded. |
| 4 | Milestones at `docs/SPEC.md:244-256`; M11 makes `+` a generic function. | partly | The table is at 244-256. M11's row says "the prelude in Julia"; that `+` becomes generic is this RFC's inference, not SPEC's words. |
| 5 | `lower-refines` proves lowered top-level code under `eval_ir` does what `reval` does. | partly | `Refine.antt:5038`: one statement, from a fresh frame, by `eval_ir` without bodies; `run_program` switches to `eval_ir_in` at the first definition (RFC 04's review). Reworded. |
| 6 | `reval` runs no method bodies. | confirmed | `Reval.antt:115-116`: `value_call_r` runs builtins only, else `threw unsupported`. |
| 7 | The refinement theorem leaves out every definition form. | confirmed | `Refine.antt:4712-4716`. |
| 8 | Calls make each step's result depend on fuel. | confirmed | `EvalIr.antt:477-479` (`step_with (r f)`), `:496-501`. |
| 9 | Nothing in the tracker records a program logic, contract language or publication plan. | confirmed | `gh issue list --search` on titles: "program logic", "hoare", "publish spec" none; "contract" only Rattle contracts (#117, #122, #287, #354, #563). |
| 10 | `lower-refines` at `Refine.antt:5038`, with `Supp` and three size bounds. | confirmed | `Refine.antt:5038-5041`. |
| 11 | `Refines` claims nothing for a starved run (`Refine.antt:5022-5026`). | confirmed | The `other` clause (`:5026`) is `Unit`; it also covers `broke` and `continued`. |
| 12 | `reval` is structural big-step with `Flow`; `while_r` at `Reval.antt:289`. | confirmed | `Reval.antt:38-44`, `:289-298`. |
| 13 | Functional big-step with a clock is Owens et al., ESOP 2016. | confirmed | Owens, Myreen, Kumar, Tan, "Functional Big-Step Semantics", ESOP 2016. |
| 14 | A program logic over `reval` needs no new theory. | confirmed | `Demo.antt:217` (`loop`): plain induction over `while_r`, rules as lemmas. |
| 15 | `eval-mono` is proved for the tree evaluator only, `EvalFuel.antt:182`; #346 open. | confirmed | `lower/proofs/EvalFuel.antt:182`; #346 open. |
| 16 | `lower/lemmas/` holds only `RunAt.antt`, so no other crate can use `lower-refines`. | confirmed | `git ls-tree 7f00e9a crates/verne/lower/lemmas/`. |
| 17 | `lowers_as_evaluated` is tested on 2,000 programs, `lower_tests.rt:678-685`. | confirmed | `:684` `Config { cases: 2000, seed: 1 }`, after `check_kept` at `:683`, in `lowering_agrees_with_the_tree_evaluator` (`:678`). |
| 18 | `docs/SPEC.md:156` says lowering has no semantic theorem. | confirmed | `docs/SPEC.md:155-157`. |
| 19 | `Supp` is `⊥` for all five definition forms (`Refine.antt:4712-4716`). | partly | Five `⊥` clauses, but `r_new` (`new`) isn't a definition: four forms and `new`. Comment at `:4711`. |
| 20 | `Walk.antt` covers body-less runs only. | confirmed | `eval/lemmas/Walk.antt:1-8`: `walk` uses `step`, not `step_with`. |
| 21 | `run_from_with` passes the remaining fuel to the callee (`EvalIr.antt:477`; comment `:496-497`). | confirmed | `EvalIr.antt:477-479`, `:496-497`. |
| 22 | `depth = 100000` (`EvalIr.antt:494`). | confirmed | `EvalIr.antt:493-494`. |
| 23 | `lw.fuel = 2^60` (`Lower.antt:678`). | confirmed | `Lower.antt:677-678`, `1152921504606846976 = 2^60`. |
| 24 | Claims through `lower-refines` are bounded by 2^60 steps of `reval`. | confirmed | Demonstrator: `while_r` gets `lw.fuel - 5` iterations; `n < 2^59` closes, `2^61` refused. |
| 25 | `field_of` answers only tuples (`Builtins.antt:761-766`). | confirmed, since superseded | True at `7f00e9a`. On `main`, #815 (`23a6c5d`) adds `p.x` through `getproperty`; `field_of` unchanged. |
| 26 | julia-in-lean: 8,838 properties (7,072/745/1,021), 107 issues, 1.13.2 and 1.15-dev; README says models can be wrong. | partly | Figures match the README as of a 2026-11-07 commit; they changed over time (910, 9,798, 6,452, 8,838) and the 2026-10-25 announcement gave about 400 bugs, 75 filed. Quotes confirmed. Dated in the RFC. |
| 27 | No K, Coq, Isabelle or Lean semantics of Julia; subtyping 2018 and 2024, Juliette, Jules, a thesis (arXiv 2310.16866). | confirmed | None found. 2018: Zappa Nardelli et al., OOPSLA; 2024: Belyakova et al., PLDI; arXiv 2310.16866 is Chung's thesis; Juliette also has a PLT Redex model (added). |
| 28 | DesignByContract.jl, Spec.jl, ArgCheck.jl are runtime checks; JET.jl doesn't verify. | not rechecked | Programs report only. |
| 29 | Wasm adopted SpecTec in 2025 because prose, formal rules and Coq in parallel doubled the work. | partly | The SpecTec post (2025-03-27): prose and formal rules by hand doubled the work; Coq was a further burden. Reworded. |
| 30 | Rules are lemmas about `reval`, so their soundness is free. | confirmed | `Demo.antt:185-192` (`while-stop`, `while-iter`), by computation. |
| 31 | Export `lower-refines` by a re-export with a transfer lemma from `lower/lemmas/`. | wrong | `lemmas/` are checked with the specs and can't import `proofs/` (verne skill; RFC 04's review). The proof must move: `Refine.antt` 5,078 lines, `RevalLen.antt` 390, `init-other`. The transfer itself is one `subst` (`Demo.antt:276-280`). |
| 32 | The world-frame lemma is provable now over `dispatch/specs`. | confirmed, for tables | `WorldFrame.antt:96`, 72 lines, checked by `check_worldframe.sh`; plants refused (`w ≤ min`, prepended entries). Store and declarations growth (`Define.antt:41`, `:50`, `:63`): `StoreFrame.antt` proves `dispatch` depends on them only through `is_sub` and `more_specific` (`store-frame`, `define-frame`) and that `nominal_le` survives appended declarations; the `types` premise `SameBelow` is forecast. |
| 33 | Contract arithmetic over the integers, and running contracts under Julia gives differential testing for free. | partly | Julia 1.14, sum loop at `n = 2^32`: `r = -9223372034707292160`; `Int64` `2r == n*(n+1)` is `true`; `2big(r) == big(n)*(big(n)+1)` is `false`. Free only with a `BigInt` expansion. |
| 34 | Verne reads contracts from the AST before lowering, with no macro execution. | confirmed | `ast/specs/Lib.antt:35-45`: `Expr` is generic over heads, so a `macrocall` node is an `Expr`; desugaring would strip it. |
| 35 | A semantic version of Jules's Def. 4.4 is statable today. | not checked | Plausible; not attempted. |
| 36 | `reval` is the source-level presentation, justified by `lower-refines`. | wrong | `lower-refines` covers linearizing only; desugaring and resolution are unproved definitions (RFC 04's review). Reworded; reference named `specs.run_program`. |
| 37 | The modelling limits are depth, `2^32` guards, fuel and interned handles. | partly | Those exist; missing: 1.14 forms parsed but run wrong. `Demo.antt:306-328`: `break _ 42` and `break blk 42` give `nothing` in `reval` and `eval_ir`; Julia gives `42` and `syntax: break blk is not inside a @label blk block`. |
| 38 | JuliaLang has no formal-spec process. | confirmed | None found; JuliaLang/julia#49273 (an RFD on representing proofs) closed as not planned, 2023-11-26. |
| 39 | `upstream-julia` collects bug reports. | confirmed | `AGENTS.md:80`, `README.md:99`; the label exists. |
| 40 | Iris needs impredicativity, which AnTT may not support (unverified). | confirmed | `rattle/antt/docs/kernel/core.md:47`: "No impredicative sort". |
| 41 | AnTT has `omega` and `grind`. | confirmed | `rattle/antt/docs/primer-pitfalls.md:62`; `grind` throughout `Demo.antt`. |
| 42 | RFC 05 says a declarative `<:` is a theorem on fragments only. | not rechecked | RFC 05 not read for this review. |
| 43 | Demonstrator: `n = w < 2^59` gives `w(w+1)/2 mod 2^64` for all fuel past some `k`. | confirmed | `Demo.antt:283-286`, `demo-closed`. |
| 44 | Forecast 150–400 lines. | confirmed | 192 lines in all, 86 for the proof proper. |
| 45 | Whether `lower` normalises in the kernel. | confirmed | `Demo.antt:45` (`parsed`), `:106` (`r-is`), `:152` (`from-bytes`), all `refl`. |
| 46 | Planting `s += i` before `i += 1` fails the proof. | confirmed | `from-bytes` computes 45; 13 claims refused. |
| 47 | Rendered area for `while`, `break`, `continue`, read by a Julia user. | partly | Written (`while-break-continue.md`, 39 of 127 lines AnTT); not yet read by a Julia user. |
| 48 | Exporting `lower-refines` is a quick fix that can go before RFC 04. | wrong | See 31; it is RFC 04's item 6, with #795's split. |
| 49 | The program logic needs `reval` to run method bodies, which RFC 04 proposes. | confirmed | Row 6; RFC 04's review re-sequences it after RFC 02's machine and #664. |
| 50 | The README's collatz terminates only conjecturally. | confirmed | `README.md:53-65`. |
| 51 | (Item 4's premise) Later definitions only add entries born after the current world. | confirmed | `Define.antt:63-70`: `define_defs` appends an entry with `min = world + 1` and `max = none`, and moves the world on; nothing deletes an entry yet. |
| 52 | (Review) `dispatch` reads the store and declarations only through `is_sub` and `more_specific`. | confirmed | `dispatch/specs/Lib.antt` (`applicable`, `beats`); `StoreFrame.antt`'s `store-frame` checks it, and dropping `more_specific` from the premise is refused. |
| 53 | (Review) `break _ 42`, `break blk 42` and `continue blk` as whole programs. | confirmed | `Demo.antt`'s `qf15-a` to `qf15-c`: `run_program` prints `nothing`, `nothing`, `3`; Julia 1.14.0-rc1 prints `42`, then `` syntax: `break blk` is not inside a `@label blk` block ``, then `` syntax: `continue blk` is not inside a `@label blk` loop ``. Clauses unchanged on `main` at `70af947`. |
