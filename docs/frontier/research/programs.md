> **Research report, stream "programs".** Written 2026-12-23 by a Sonnet research agent, read-only against `main` at `7f00e9a`, and kept as written. Claims marked **[memory]** or **[inferred]** were not checked. The proposals in `../rfcs/` say which claims were rechecked. Paths into the agent's scratch folder now live under `probes/programs/`, scripts only: large outputs and downloaded papers were left out.

# Proofs about Julia programs, and Verne's specs as a published semantics

Research stream report, 2026-12-23, against `main` at `7f00e9a`. Nothing in the repository or on GitHub was changed. No bazel or antt run was made, so no claim here rests on a new build.

**Marks.** Unmarked: read in the file, issue or page cited. **[memory]**: from my own knowledge, not reopened. **[inferred]**: my conclusion. Code paths are relative to `crates/verne/` unless they start with `docs/` or `tools/`.

## 0. Summary

- Verne already has more of the chain than the brief assumes. `lower-refines` (`lower/proofs/Refine.antt:5038`) proves that a lowered top-level statement run by `eval_ir` does what `reval`, a tree-shaped semantics over resolved code, does. A program logic over `reval` is therefore within reach for loops and straight-line code.
- It stops exactly where Julia programs start: user functions. The refinement theorem leaves definitions out, and `Walk.antt` covers only runs with no method bodies.
- One current encoding will bite early: "out of fuel inside a call" and "Verne doesn't support this" are both Julia `Exception` values. `try`/`catch` (M10) would be able to catch them unless someone stops it.
- Nobody else has a broad formal semantics of Julia that I could find. There is, however, a large and very recent effort to model Julia `Base` by hand in Lean, which is a natural consumer and partner.

## 1. Where Verne stands

### 1.1 What exists

| Piece | Where | What it gives a program proof |
|---|---|---|
| Tree evaluator `eval` | `eval/specs/Eval.antt` | M4 only: Int64, Bool, `nothing`, globals, builtins, chains, `&&`/`||` (header of the file). No `while`, no `if`. |
| Resolved-code evaluator `reval` | `lower/specs/Reval.antt` | Structural, big-step, `Flow` for break/continue/return/starved. Covers what `lower` lowers for statements, including `while` (`while_r`, line 289), but a call runs with no method bodies (README, "Resolved code as a tree"). |
| IR evaluator `eval_ir`, `run_program` | `eval/specs/EvalIr.antt` | Frames, statement steps, step fuel, calls into method bodies, dispatch, world. |
| `lower-refines` | `lower/proofs/Refine.antt:5038` | `eval_ir (k+f)` of the lowered code equals `reval`'s result, for some `k` and all `f`. Premises are size bounds and `Supp`. |
| `program-lowers` | `lower/proofs/Front.antt` | M4 files: `run_program` agrees with `e.run`, including the trace. |
| `eval-mono` | `lower/proofs/EvalFuel.antt:182` | Fuel monotonicity for the tree evaluator only. #346 is open for `eval_ir`. |
| `walk`, `run_from-walk`, `walk-append` | `eval/lemmas/Walk.antt` | Run a segment of IR and compose segments. Body-less runs only. |

Two corrections to the framing:

- `lowers_as_evaluated` is not a theorem. It is a tested property on 2,000 generated programs (`lower/src/lower_tests.rt:678-685`). The theorems are `lower-refines`, `program-lowers` and `m4-lowers`.
- `docs/SPEC.md:156` still says lowering "is part of the definition and has no semantic theorem". The crate ledger now lists `lower-refines` as proved. SPEC is stale.

A third point matters for any outside user. `lower/lemmas/` holds only `RunAt.antt`. `lower-refines` lives in `proofs/`, so a proof about a program in another crate has no exported way to use it **[inferred from the crate convention in SPEC]**.

### 1.2 What is planned

#101 (horizon epic) names proofs about programs. #356 (open) is the Jules/Juliette spike. #346 (fuel monotonicity) is open. M8 #27 (heap), M9 #28, M10 #29 (exceptions), M11 #30 (prelude, modules), M12 #31. I found no issue for a program logic, a contract language, extending `reval`/`lower-refines` to definitions, or publishing the specs. #344 recorded Jules as the closest published work and Juliette as a candidate spec for world age. `docs/design/world-age.md` has since adopted Juliette as reference and records where 1.14 differs from it.

## 2. The frontier

### 2.1 Julia itself

- I found no K, Coq, Isabelle or Lean semantics of Julia as a language. What exists formally is partial: subtyping (Zappa Nardelli et al. 2018; julia-sub 2024), Juliette (world age), Jules (type stability), and a thesis on gradual typing for Julia (arXiv 2310.16866). A Discourse thread from about 2021 has Stefan Karpinski saying no formal system backs Julia's semantics beyond subtyping.
- **Julia-in-Lean (October 2026).** Miles Cranmer posted "Formalizing Julia in Lean (and finding 400+ bugs in Base)" on 2026-10-25. Each Julia function gets a hand-written Lean model that follows the source line by line; docstring promises become propositions that AI agents try to prove or refute; models are differential-tested. The repository reports 8,838 properties, 7,072 proven, 745 refuted, 1,021 open, and 107 issues filed, against 1.13.2 and a 1.15-dev commit. The README states the models can be wrong and that testing "does not establish" faithfulness. The repo page describes no general semantics of dispatch or types.
  - What this means for Verne **[inferred]**: there is demonstrated community demand for proofs about Julia code. The weak link there, model-to-Julia fidelity, is the thing Verne has: a semantics of the language, from source bytes, so a model need not be written by hand. Verne lacks breadth (no arrays, strings or structs-with-field-access yet).
- Contracts: the search found runtime-checking packages only (DesignByContract.jl, Spec.jl's `@pre`, ArgCheck.jl) and no static verifier for Julia functions. JET.jl is abstract-interpretation error finding, not verification **[memory]**. JuliaLang/julia #49273 asks for easier application of formal methods; InterfaceSpecs.jl is an experiment in interface specs.

### 2.2 Program logics: what fits AnTT and Rattle

| Approach | What it does | Fit for Verne **[inferred]** |
|---|---|---|
| Functional big-step semantics with a clock (Owens et al., ESOP 2016 **[memory]**), proof by induction on the definitional interpreter | Reason by unfolding `eval`; loops by induction | **Best now.** `reval` is exactly this. No new theory needed. |
| Hoare triples defined over that semantics (CompCert-style, or Dafny-like weakest preconditions computed over the tree) | Compositional rules `{P} e {Q}` per `Res` constructor | **Best next.** Each rule is a lemma about `reval`; soundness is free because rules are proved, not axiomatized. |
| Separation logic (Iris; CFML; CakeML characteristic formulae, ESOP 2017) | Framing over a mutable heap | Needed only after M8. Iris depends on step-indexing and an impredicative logic that AnTT does not ship as far as I saw **[unverified]**. A first-order separation logic over a finite-map heap (as CFML's **[memory]**) is definable as ordinary predicates. |
| Program logics from interaction trees (Vistrup, Sammler, Jung, "Program Logics à la Carte", POPL 2025) | Logic assembled per effect | AnTT has no coinduction (`antt/docs/primer-pitfalls.md`, W-types instead). Borrow the per-effect modularity, not the machinery. |
| Aeneas (ICFP 2022), hax | Translate source to pure functions in a prover | Aeneas relies on Rust's ownership **[memory]**, which Julia lacks. A translation is still possible for the pure fragment (no aliasing before arrays), proved per program against `reval` (translation validation). |
| Creusot/Why3, Verus, Liquid Haskell, F*/Low*, Dafny | Contracts plus SMT | Verne has no SMT bridge; AnTT has `omega` and `grind`. Take their surface design (contracts, invariants, measures, spec-level integers), not their backend. |
| Matching-logic / K reachability (Stefănescu et al., OOPSLA 2016) | Derives a verifier from the operational semantics itself | The closest in spirit to "Verne's spec is the definition". Its lesson: prove one language-independent rule (circularity, i.e. coinductive loop rule) over the step relation. With fuel, the analogue is induction on fuel over `walk`. |

The key choice is **tree or IR**. SPEC says the meaning of a program is its IR. But loop invariants over IR need program points, SSA values and merge slots, all artefacts of lowering. `lower-refines` lets a proof work on `reval` and transfer the result to the IR, which is the same structure CompCert uses between source-level reasoning and compiled code **[memory]**. Recommend: reason on `reval`, never on IR, except for JIT-level claims.

### 2.3 The demonstrator

**Step 1: a loop at top level, no functions.** With `n` a global of Main:

```julia
let i = 0, s = 0
    while i < n
        i += 1
        s += i
    end
    s
end
```

Claim: for every `w` below a bound, in the process whose only global is `n = int w`, `eval_ir` of `renumber (lower …)` finishes with `int (w(w+1)/2 mod 2^64)` for all fuel past some `k`.

Chain: (a) an invariant lemma over `while_r` by induction on the remaining iterations: from slots `(i, s)` with `i ≤ w` and `s = i(i+1)/2 mod 2^64`, `while_r f` with `f > w - i` ends with `s` final; (b) compute the `let`'s initialisation; (c) discharge `Supp` and the three size bounds; (d) apply `lower-refines`.

What is there: `lower-refines`, `while_r`, builtin specs. What is missing: export of `lower-refines`; arithmetic lemmas over words (`<` and `+` on `ℕ`-encoded Int64); a way to state "Main does not bind `<` or `+`" (trivial for this `p`, needed in general, because the IR calls them as Main globals through `read_global`).

One constraint is visible already: `lower-refines` speaks about `reval lw.fuel` with `lw.fuel = 2^60` (`lower/specs/Lower.antt:678`), and `Refines` claims nothing when that run is starved (`Refine.antt:5022-5026`). So `w` must be below about `2^60`. Size **[inferred]**: 150 to 400 lines of AnTT.

**Step 2: the same loop inside `function f(n::Int)`.** This is outside `lower-refines` (`Supp` is `⊥` for definitions) and outside `Walk.antt`. It needs:

1. `reval` for method calls, or IR-level loop reasoning inside the callee.
2. A predicate like `Resolves p w "f" (Int64) body`: in world `w`, the table dispatches this call to this body. Contracts must be relative to it.
3. A store-extension lemma: a call interns its argument types (`call_type`, `apply` in `EvalIr.antt`), so dispatch must be shown stable as the store grows.
4. A depth premise: `runner` allows `depth = 100000` nested calls (`EvalIr.antt:494-499`), so every contract needs "at least d levels free".
5. A segment lemma for bodies. `step` is `step_with (runner none depth 0)`. With bodies, `run_from_with r bs ci (suc f)` passes `r f`, the remaining fuel, to the callee (`EvalIr.antt:477`). So a step's result depends on the fuel, and `walk ci k`, which has no fuel argument, cannot be generalized without fuel monotonicity for callees (#346) **[inferred]**.

Size **[inferred]**: a few thousand lines, most of it item 1 or item 5.

The README's `collatz` is a poor demonstrator: its termination is an open problem, so only partial correctness ("if it returns, ...") can be stated.

### 2.4 How a Julia programmer would write contracts

Options, in order of cost:

1. **A separate AnTT file** naming the function. Zero language work; only people who know AnTT can use it.
2. **A small package of macros** (`@requires`, `@ensures`, `@invariant`, `@decreases`) that expand to nothing, or to runtime asserts, under real Julia. Verne reads them from the AST before lowering, so it needs no macro execution (M12). Expressions are Julia, evaluated by the semantics.
3. **A logic language** with quantifiers and mathematical integers, as in Verus or Creusot **[memory]**.

Recommend 2 with one rule fixed early: contract arithmetic is over mathematical integers, with explicit conversion from `Int64`. Julia's ints wrap, and `@ensures result >= n` means different things in the two readings. Option 2 also gives differential testing for free: the same contract runs as an assertion under reference Julia.

### 2.5 Specs as a published semantics: what others learned

- **Wasm SpecTec** was adopted by the Community Group for authoring the standard (announced 2025-03-27). The stated reason: hand-maintaining prose, formal rules and a Coq mechanization in parallel doubled the work, and WasmCert struggled to keep up. SpecTec generates the typeset spec, prose, Rocq definitions and a meta-interpreter from one source, and runs the test suite through the interpreter.
- **ESMeta**: a PLDI 2026 tutorial page says TC39 decided to integrate it into CI for the JavaScript spec and test suite (single secondary source).
- **Rust**: in March 2025 the project adopted the Ferrocene Language Specification, a prose document, under its spec team. **MiniRust** is a separate, self-described "extremely incomplete" effort: an interpreter written in a Rust-like pseudo-code, transpiled to run and be tested.
- **K** (KJS PLDI 2015, K-Java POPL 2015, KEVM CSF 2018), **JSCert/JSExplain**, **CakeML**, **Sail**, **Lem**, **Ott** **[memory]**: the durable successes are those where the semantics is executable, tested against the real implementation or suite, and used by someone for something (compiler proofs, conformance, ISA manuals). JSCert-style research semantics that track an older version tend to stall when the language moves **[memory]**.

Where Verne is unusual **[inferred]**: it is executable through a binary proved equal to the spec (not through a separate meta-interpreter), and it is differential-tested at scale. It is weaker on readability. The `crates/verne/*/specs` folders are about 15,300 lines of AnTT, and they are shaped for refinement: the parser spec follows `julia/parser.jl` function by function, and `eval_ir` carries implementation bounds (`2^32`, `2^64` guards in `declare_m` at line 357 and `apply` at line 215, fuel, a `runner` function, interned type handles).

**Community.** Do not ask JuliaLang to adopt anything. There is no formal-spec process to plug into (I found none). Offer things that help them now: divergence reports with reproducers (ADR 0001 already collects proven bugs), a litmus suite for scope, world age and dispatch specificity, and, later, a rendered reference for one narrow, contested area. World age or method specificity are good choices, because the implementation is currently the only spec.

### 2.6 Jules and Juliette over Verne (#356)

**Jules** has immutable struct and abstract types, a method table, register instructions with conditional calls `%i ← %j ? m(%k) : %l`, and no loops. Its dispatch and inference are parameters: a Dispatch Contract (Def. 4.2) and requirements of Soundness (4.1) and Monotonicity (4.2) on inference `I`. Definition 4.4 (stable, grounded) and Theorem 4.10 (grounded code reaches only stable callees, given a context-insensitive `I`) are relative to `I`. Theorems 4.12 to 4.16 give correctness of the devirtualizing JIT.

| Item | Over Verne today | Needs |
|---|---|---|
| Def. 4.4 | Not as written: Verne has no `I`. A **semantic** version is statable: for all argument values of concrete types `T`, every run that returns gives a value of one type; grounded if every `Frame.values` entry and slot does, along all runs. | `typeof` over `Value` (exists with #740); a collecting predicate over steps |
| Req. 4.1 soundness | Statable as the soundness of a **checker** `check : CodeInfo → argtypes → Option typing` | A small type checker over IR. This is the bridge to a JIT. |
| Def. 4.2 dispatch contract | Verne's dispatch picks "more specific than every other applicable", with non-transitive specificity; Jules asks for a subtype-least method | A lemma that the two coincide on nominal and concrete tuple signatures. #646 (asymmetry) is related. |
| Fig. 8, Thm. 4.12-4.16 | No `invoke` statement | #353 |

Covered fragment **[inferred]**: functions over `Int64`, `Bool`, `Float64` and tuples, with positional typed methods, calls and (beyond Jules) loops. Field access on a struct instance is not yet in: `field_of` answers only tuples (`eval/specs/Builtins.antt:761`). So Jules's central example, a field of abstract declared type, is out until it is.

**Juliette**'s Theorem 4.3 (determinism) is free: `eval_ir` is a function. Progress becomes "no run ends in `unsupported`" for a stated fragment, which needs the separation in risk 1. Its Lemmas 4.4/4.5 (context irrelevance) have a cheap and useful analogue: *dispatch in world `w` is unchanged by entries whose first world is after `w`*. That is a frame rule for contracts, provable now over `dispatch/specs`. Theorem 4.10 (table optimization) needs `invoke` and a method optimization judgement, and should wait for a JIT. `world-age.md` already records that 1.14 snapshots at top-level statements and `latestworld`, not at every global call, so state theorems about Verne's rule, not Juliette's.

## 3. Far-out risks, ranked

### R1. Model aborts are Julia exceptions

`Exception` includes `unsupported` and `exhausted` (`base/specs/Lib.antt:105-113`). A callee that runs out of fuel yields `fail exhausted` in its caller (`EvalIr.antt:181`), converted back only at the outermost level (`out_of_calls`, line 520).

- **Goes wrong:** with `try`/`catch`/`finally`, a handler catches `exhausted` or `unsupported`. Then a program prints output Julia never would ("never with different behaviour" breaks), more fuel changes a finished result (fuel monotonicity is false), and `Refines`-style statements stop composing.
- **Bites:** M10 (#29), whose checklist does not mention it. Also blocks any safety theorem ("never gets stuck").
- **Fix now:** a third case in `Step`/`Outcome` (`abort`, for `Unsupported` and `OutOfFuel`) that no handler sees. **Late:** every handler in `eval`, `reval`, `eval_ir`, their proofs, and `lower-refines` must instead carry "except these two".
- **Confidence:** high on the encoding; medium that M10 would get it wrong unprompted, since the authors may special-case it.

### R2. The reasoning layer stops at function boundaries, and the gap widens

`Supp` is `⊥` for definitions; `reval` has no method bodies; `Walk.antt` and `eval-mono` cover the body-less or tree cases only. New constructs (#740 types, then structs, then exceptions) land in `eval_ir` first.

- **Goes wrong:** the only route to a claim about a Julia *function* is IR-level reasoning with fuel-dependent steps. Each milestone adds cases to a semantics with no source-level counterpart, and `lower-refines` covers a shrinking share of real programs.
- **Bites:** the proofs horizon; in practice from M7 (dispatch) on.
- **Fix now:** decide that every construct lands in `reval` and `pass-refines` with it, or explicitly that it does not. Do #346 before more call-like statements. **Late:** a second refinement campaign over a much larger IR (`Refine.antt` is already 4,813 non-blank lines).
- **Also:** #795 reports `lower`, `types` and `eval` past the line budget, which raises the price of late work.
- **Confidence:** high.

### R3. Base in Julia makes proof by unfolding impractical, and the world is open

Today `a + b` is a builtin that specs evaluate directly. M11's prelude, and later upstream `Base` (#103), make it a generic function dispatched over a large method table, extensible by the program.

- **Goes wrong:** every proof step about arithmetic unfolds interning, specificity and table search. Normalisation cost in AnTT grows with the size of `Base`. A contract for `f` is silently false in a world where someone added a more specific `+`.
- **Bites:** M11, then loading `Base`.
- **Fix now:** design contracts as *per method signature*, with a resolution premise (`Resolves`) and a world-frame lemma, so that proofs never unfold dispatch for a method with a contract. Keep a proved "primitive on concrete types" lemma per builtin and require the prelude to preserve it. **Late:** every program proof is rewritten when `+` stops being a builtin.
- **Confidence:** medium. Kernel performance on large tables is unmeasured.

### R4. Implementation bounds and representation are part of the semantics

`depth = 100000` decides where `StackOverflowError` occurs; `2^32`/`2^64` guards turn large programs into `unsupported`; values carry type-store handles and function declaration indices (`Value.typ`, `Value.function`, `base/specs/Lib.antt:34-41`).

- **Goes wrong:** a published semantics says things that are about Verne, not Julia; program theorems carry side conditions about indices; two processes with equal behaviour have unequal values, so equivalence needs renaming.
- **Bites:** M8 (heap handles multiply the problem) and publication.
- **Fix now:** document each bound as a *resource limit* that yields `abort` (R1), and gather them in one predicate `WithinLimits`. State the heap spec with fresh handles and no reuse. **Late:** rewriting theorems.
- **Confidence:** medium-high.

### R5. The heap spec fixes what program proofs must say

SPEC and #27 plan a finite-map store, with a collector "proved to leave the reachable part of the model unchanged". That is the right direction.

- **Goes wrong if:** `eval_ir` steps mention collection points, handle reuse, or capacity. Then no local reasoning is possible: any allocation may change the whole store. Separately, mutation makes aliasing observable, so the pure translation route (2.2) ends and framing becomes necessary.
- **Bites:** M8.
- **Fix now:** the semantics allocates monotonically and never frees; collection is a separate refinement theorem up to reachability. Put per-object reads and writes behind lemmas (`read-write-same`, `read-write-other`, `read-alloc`), which are the seed of a frame rule. **Late:** high.
- **Confidence:** medium. I found no heap crate yet, so nothing is foreclosed.

### R6. It is unknown whether AnTT can compute the front end on a real program

An end-to-end claim from source bytes needs `specs.lex → parse → to_expr → lower` on a concrete file inside the kernel, and `Supp` and size bounds need `lower`'s output. `tools/python/toolkit.py:78-95` already runs `antt nf` on specs, and `spec_parse.py` does so for the parser, so it works at some scale. I have no timing.

- **Goes wrong:** claims must start from a hand-written `Res` or `CodeInfo` term, and the source link is only tested.
- **Fix:** translation validation (CakeML's proof-producing style **[memory]**): the verne binary emits the term; a proof checks it in pieces. Cheap to decide now by measuring.
- **Confidence:** unknown, hence listed.

### Smaller

Three semantics (`eval` over `Expr`, `reval`, `eval_ir`) leave "which is the definition?" open for publication. JuliaLowering is still at rc1 for the reference version, and `lower`'s spec mirrors its choices; a published semantics needs a version tag per Julia minor release.

## 4. Proposals

### P1. Separate model aborts from Julia exceptions, before M10

**Problem.** R1.

**Proposal.** Give the step monad three results: `done`, `fail Exception` (Julia's, catchable), `abort Abort` (`Unsupported`, `OutOfFuel`; never catchable). Remove `unsupported` and `exhausted` from `Exception`. State `StackOverflowError` as what it is, a catchable Julia exception with a documented limit. Add the lemma "a finished, non-aborted run is unchanged by more fuel" (#346) for `eval_ir`, including calls.

**Alternatives.** Special-case the two constructors in every handler (cheap once, easy to forget, and each proof must re-argue it). Make fuel a separate top-level result only (does not cover `unsupported`).

**Cost now.** `Monad.antt` is 84 lines, but 89 spec lines in `eval/specs` mention `unsupported`, and proofs that split `Outcome` will need a case. One focused layer **[inferred]**.

**Saves later.** Handler proofs in M10; `finally` semantics; a clean progress theorem; monotonicity, hence `walk` for bodies.

**First step (one session).** In a scratch copy, add a toy `catch` statement to a ten-constructor model of `Step` and attempt to prove fuel monotonicity with the current encoding. Show the counterexample, then the proof with `abort`. Then count the `unsupported`/`exhausted` sites to estimate the real change.

**Open questions.** Should an abort keep the process (trace so far)? The CLI needs it. Is `StackOverflowError`'s depth meant to match Julia observably, or is it a resource limit that should abort?

### P2. A program logic over `reval`, with contracts per method

**Problem.** R2, R3; there is no way to state "function `f` satisfies P".

**Proposal.**
1. Define `Returns cfg e s v s' := ∃k. ∀f ≥ k. reval f … = (value v, s')`, and triples over it, plus the analogues for throwing and for partial correctness.
2. Prove one rule per `Res` constructor used, with `while` taking an invariant and a decreasing measure.
3. Export `lower-refines` and a transfer lemma in `lower/lemmas/`, so a triple over `reval` yields a fact about `eval_ir`.
4. Extend `reval` to method bodies and `Supp` to definitions; contracts are stated against `(name, signature)` with a `Resolves` premise.
5. Surface syntax: a `VerneContracts.jl` with `@requires`, `@ensures`, `@invariant`, `@decreases`, no-ops or asserts under Julia.

**Alternatives.** IR-level Hoare logic over `walk` (matches "meaning is the IR", but invariants talk about SSA slots, and proofs break when lowering changes). Characteristic formulae (a generator proved sound once; attractive after M8, more work now). Extraction to pure AnTT functions per program (pleasant for pure code, ends at mutation). Export to Lean to meet julia-in-lean (no AnTT-to-Lean path that I know of; `antt/docs/export-format.md` not read).

**Cost now.** Steps 1 to 3 are small. Step 4 is a real campaign; it is cheaper before structs and exceptions than after.

**Saves later.** Fixes the shape that new semantic constructs must satisfy; keeps the proofs horizon reachable.

**First step (one session).** The demonstrator of 2.3, step 1: the sum loop, proved over `reval`, transferred by `lower-refines`, for all `n < 2^59`. Measure: lines of proof, check time and memory, and whether `lw.lower` of the program normalises in the kernel (this also answers R6 for lowering). Plant one bug (`s += i` before `i += 1`) and see the proof fail.

**Open questions.** Is a claim about `reval` plus `lower-refines` acceptable as "about the program", given SPEC says the IR is the meaning? Are partial-correctness claims (collatz) wanted? Who is the user: maintainers checking `Base` methods, or Julia programmers?

### P3. Publish a reference semantics of a named core, versioned with Julia

**Problem.** Verne's specs may be the broadest formal description of Julia's core, but nobody can read them as one, and they mix definition with resource limits (R4).

**Proposal.**
1. Name the artefact and its scope: "Verne Core, for Julia 1.14", with `eval_ir` plus `lower`, types and dispatch as normative, and `reval` as the source-level presentation justified by `lower-refines`.
2. A generated document: per construct, the AnTT clause, a sentence of prose, the conformance programs that exercise it, and the claim status from the proof ledger. Generate it from the sources (SpecTec's lesson: never hand-copy).
3. Keep a list of **intentional** differences (ADR 0001) and **modelling limits** separate from each other.
4. Tag a release per Julia minor version, with its conformance suite as part of it.
5. Engage in small pieces: bug reports with reproducers, litmus tests for world age and specificity, and contact with the julia-in-lean author about using Verne as a differential oracle for hand models. Consider a paper once P2 gives a theorem about a program.

**Alternatives.** Rewrite a clean declarative semantics beside the specs and prove equivalence (best reading experience, doubles maintenance; do it only for subtyping and dispatch, where declarative forms exist). Publish the raw `specs/` folders (free, unreadable to most). Target adoption by JuliaLang (no process to adopt it into; premature).

**Cost now.** Low if limited to a generator and a construct-to-test index. Readability edits to specs compete with proof performance, so measure before restructuring.

**Saves later.** Comments that are written while the construct is fresh; a stable place to record divergences; outside review of the one thing proofs cannot check, a wrong spec.

**First step (one session).** Render one area, `while`/`break`/`continue` through `lower` and `reval`, as a two-page document with its conformance programs linked, and ask one Julia user to read it. Measure: how much of the AnTT could be shown verbatim.

**Open questions.** Is publication a goal or a by-product? Under what name and licence? Should the spec aim at the parts of Julia where the implementation is the only spec, ahead of breadth?

## 5. What I could not verify

- Whether AnTT supports impredicativity or step-indexing adequate for an Iris-style logic.
- Kernel time to normalise `lower` or `eval_ir` on a real program.
- Whether `lemmas/` may re-export a theorem from `proofs/`.
- The julia-in-lean figures come from its README and forum posts; I did not audit the repository.
- All proof-size estimates.
- I did not read `Front.antt`'s `M4` definition beyond its head, or the `cli`, `types` and `dispatch` specs in detail.

## 6. Sources

**Repository** (`main` at `7f00e9a`): `docs/SPEC.md`, `docs/PROOFS.md`, `docs/design/world-age.md`; `eval/specs/{Eval,EvalIr,Monad,Process}.antt`, `eval/lemmas/Walk.antt`, `base/specs/Lib.antt`, `lower/specs/{Reval,Run,Lower}.antt`, `lower/proofs/{Refine,EvalFuel,Front}.antt`, `lower/README.md`, `lower/src/lower_tests.rt`; `tools/python/toolkit.py`. Issues #27, #29, #30, #101, #102, #344, #346, #356, #604, #795. Rattle: `rattle/docs/{GUIDE,THREAT_MODEL}.md`, `skills/antt/SKILL.md`, `antt/docs/primer-pitfalls.md`.

**Papers and pages opened**
- Pelenitsyn, Belyakova, Chung, Tate, Vitek. Type Stability in Julia. OOPSLA 2021. https://arxiv.org/abs/2109.01950
- Belyakova, Chung, Gelinas, Nash, Tate, Vitek. World Age in Julia. OOPSLA 2020. https://arxiv.org/abs/2010.07516
- https://discourse.julialang.org/t/formalizing-julia-in-lean-and-finding-400-bugs-in-base/140243 and https://github.com/MilesCranmer/julia-in-lean
- https://discourse.julialang.org/t/are-there-julia-operational-semantics-available/52923
- https://webassembly.org/news/2025-03-27-spectec/
- https://github.com/minirust/minirust

**Seen only as search results**
- https://blog.rust-lang.org/2025/03/26/adopting-the-fls/
- https://pldi26.sigplan.org/details/pldi-2026-tutorials/5/Mechanized-Specifications-for-Real-World-Programming-Languages
- Vistrup, Sammler, Jung. Program Logics à la Carte. POPL 2025. DOI 10.1145/3704847
- https://fsl.cs.illinois.edu/publications/stefanescu-park-yuwen-li-rosu-2016-oopsla
- https://www.microsoft.com/en-us/research/publication/aeneas-rust-verification-by-functional-translation/
- https://www.cl.cam.ac.uk/~mom22/esop17.pdf
- https://arxiv.org/pdf/2310.16866, https://arxiv.org/abs/1912.08255
- https://github.com/JuliaLang/julia/issues/49273
- https://discourse.julialang.org/t/designbycontract-jl-dbc-interface-for-julia-feedback/49079

**[memory], not reopened:** Owens, Myreen, Kumar, Tan, Functional Big-Step Semantics (ESOP 2016); Charguéraud, CFML (ICFP 2011); KJS, K-Java, KEVM, JSCert (POPL 2014), Sail (POPL 2019), Lem, Ott; Creusot, Verus, Dafny, F*/Low*, Liquid Haskell, hax; JET.jl.
