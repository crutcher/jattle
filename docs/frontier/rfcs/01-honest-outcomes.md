# RFC 01: Honest outcomes: aborts aren't exceptions, type queries can give up, exceptions are values

> **Verdict: pending review.** Brief: [../reviews/01-honest-outcomes.md](../reviews/01-honest-outcomes.md).

*Scratch draft, 2026-12-23, against `main` at `7f00e9a`. Not a decision. Paths without a prefix are under
`crates/verne/`; line numbers are at `7f00e9a`. Research behind it: the control report (R1–R2), the
programs report (R1) and the types report (R1), in `docs/frontier/research/`. Three of the nine research
streams found the core problem on their own.*

## Context

Verne is Julia 1.14's core, written in Rattle (a verified language) with specs and proofs in AnTT. Each
Rattle function has a contract that equates its result with an AnTT spec function, so the specs are the
semantics a reader trusts. Programs run through lowering to IR and `eval_ir` (`eval/specs/EvalIr.antt`);
a tree evaluator `eval` (`eval/specs/Eval.antt`) is an older reference for M4's subset.

Milestones involved (`docs/SPEC.md:244-256`): **M7** functions and dispatch (landing now, #740), **M9**
parametric types (`where`, `UnionAll`, bounded type variables), **M10** exceptions and text (`try`,
`catch`, `finally`, `throw`). The parts touched: the `Outcome` and `Exception` types
(`base/specs/Lib.antt`), the step monad (`eval/specs/Monad.antt`), both evaluators, the fuel proofs
(`lower/proofs/EvalFuel.antt`), and every type query that returns `Bool` (`is_sub`, `fast_sub`,
`more_specific`, `intersect`, `union_of`, `dispatch`).

## Problem

Verne's semantics has one failure channel, `thrown Exception`, and three different things travel in it:

1. Julia's exceptions (`MethodError`, `UndefVarError`, …), which Julia programs may catch.
2. Verne's own limits: running out of fuel (`exhausted`) and "not supported by Verne yet"
   (`unsupported`). These are not Julia behaviour.
3. Soon, "the type checker gave up". Julia's subtyping is undecidable, so once M9 brings bounded type
   variables, a total `is_subtype` needs a budget, and `Bool` can't say the budget ran out.

| Bites at | What breaks |
|---|---|
| M10 (#29), the first `try`/`catch` | A catch-all handler catches `exhausted` or `unsupported`. More fuel then changes a finished result, so fuel monotonicity (#346) is false, and with it SPEC's refinement claim "for some fuel `specs.eval` returns the same outcome". A handler around an unsupported builtin carries on with behaviour Julia never has, which breaks SPEC's "never with different behaviour". |
| M9 (#28), bounded type variables | A total `is_subtype` needs fuel. Answering `false` when it runs out silently changes dispatch, `union_of` (so printing and `===`), `intersect` (a false "empty" misses an ambiguity) and `more_specific`, which *negates* `<:`, so a false "no" can turn into "more specific". |
| M10 | `throw(42)` and user exception structs can't be expressed: `thrown` carries a closed spec enum. |

Today the fix is a mechanical change. After M10 it is the same change plus every handler case, and its
proof, written in between.

## Evidence

Each item says whether it was rechecked (for the draft, or for this revision on 2026-12-23) or comes
unchecked from a research report.

- **Verne's limits are `Exception`s.** `base/specs/Lib.antt:95-125` defines `Exception`, which includes
  `stack_overflow` (`:105`), `unsupported` (`:107`) and `exhausted` (`:113`, "the interpreter's fuel ran
  out inside a call"). *Rechecked.*
- **The tree evaluator reports fuel as a Julia error.** `eval/specs/Eval.antt:349`:
  `eval zero e s = (thrown stack_overflow, s)`. Running out of nesting fuel becomes Julia's
  `StackOverflowError`, which a Julia program may legitimately catch. *Rechecked.*
- **IR calls too.** `eval_ir`'s `runner` returns `thrown stack_overflow` at depth zero
  (`eval/specs/EvalIr.antt:500`), and `run_callee` maps a callee's `OutOfFuel` to
  `Exception::Exhausted` (`eval/src/eval_ir.rt:625`). *Rechecked.*
- **The fuel proof leans on "everything propagates".** `lower/proofs/EvalFuel.antt:1-3`: "Every form
  passes an exception out, so a part that ran out would make the whole run out." A `try` makes that
  sentence false. *Rechecked.*
- **The step monad has two cases.** `eval/specs/Monad.antt:35` lifts an `Outcome` with exactly `ok` and
  `thrown`. *Rechecked.*
- **Type queries return `Bool` everywhere.** `is_sub`, `fast_sub` and `more_specific` appear on 216 lines
  of AnTT under `crates/verne/` (378 with the Rattle code). `dispatch`, `eval` (`Ambiguity`, `Closest`,
  `Reflect`) and `ir` depend on them returning `Bool`. Dispatch's three claims, `dispatch-runs`,
  `dispatch-none` and `dispatch-ambiguous`, are in `dispatch/lemmas/Dispatch.antt` (ledger rows in
  `dispatch/PROOFS.md:8-10`). *Rechecked; the draft's "244 lines" is corrected here.*
- **Julia's own subtyping loops.** On 1.14.0-rc1, the PLDI 2024 gadget
  (`docs/frontier/research/probes/types/probe/u.jl`):
  ```julia
  struct P{A,B} end
  Neg(T) = Ref{>:T}
  Kappa(T) = P{Y, <:Neg(Y)} where Y>:T
  const Theta = P{Z, <:Neg(Kappa(Z))} where Z
  r = try Kappa(Theta) <: Theta catch e typeof(e) end
  ```
  prints `Warning: detected a stack overflow; program state may be corrupted, so further execution
  might be unreliable.` and then `StackOverflowError`. *Rechecked.* Julia's specificity isn't an order
  either: the same probe finds a three-method cycle, `(true, true, true)`. *Rechecked.*
- **Undecidability.** Belyakova, Chung, Tate and Vitek, *Decidable Subtyping of Existential Types for
  Julia* (PLDI 2024, https://doi.org/10.1145/3656421), show Julia's subtyping is undecidable and give the
  decidable fragment julia-sub. *From the types report.*
- **Rendering is outside the evaluator.** Uncaught errors are rendered by `render_uncaught`
  (`cli/specs/Lib.antt:353`), after the run. Julia's `showerror` is an ordinary method that user code can
  extend, so rendering must move into the evaluator or the prelude by M10/M11. *Rechecked (location).*

## Proposal

```
Outcome = ok Value | thrown Exception | aborted Abort
Abort   = out_of_fuel | unsupported | gave_up Query     -- no handler, no `finally`, sees these
Verdict = yes | no | gave_up                            -- every store-level type query
Exception gains: raised Value                           -- `throw(42)`, `throw(MyError(...))`
```

1. **`aborted`.** Add `aborted Abort` to `Outcome` and to the step monad (`eval/specs/Monad.antt`).
   Move `unsupported` and `exhausted` out of `Exception`. `catch`, `finally` and `current_exceptions` see
   only `thrown`. An abort runs no `finally` and keeps the trace so far, so the CLI can still print it.
2. **The tree evaluator.** `eval zero` returns `aborted out_of_fuel`. From then on `stack_overflow` means
   only Julia's stated depth limit.
3. **`EvalFuel`'s argument** becomes "every form passes an abort out", which stays true under `try`.
   State #346 for `eval_ir` in the same form.
4. **`Verdict`.** Type queries on the store (`is_subtype`, `intersect`, `more_specific`, `union_of`,
   `dispatch`) return a verdict. Stage A (today's types, without type variables) gets one theorem, "never
   `gave_up`", so every existing claim survives unchanged. A `gave_up` lifts to `aborted (gave_up q)`.
   With type variables, a give-up on any one method table entry makes the whole dispatch give up; the
   entry isn't silently dropped.
5. **Values as exceptions.** Add `raised Value` and a total `reify : Defs → Exception → Value`, the only
   reader at `catch`. Built-in exceptions become instances of seeded struct types (#740 brings structs)
   when M10 needs fields (`e.args`, `e.var`). `thrown : Value` can replace the enum later, if `reify` is
   the only reader.

## Alternatives

- **A `catchable` flag on `Exception`.** Smaller, but every handler must remember to test it, and no
  proof forces it.
- **`thrown : Value` now.** Cleanest, but it touches every builtin contract and waits on seeded exception
  types.
- **Map a type `gave_up` to Julia's `StackOverflowError`** (the types report's suggestion). That copies
  Julia where Julia itself overflows. But where Verne's budget runs out on a query Julia answers, it turns
  a Verne limit into catchable Julia behaviour. Julia's own warning above ("program state may be
  corrupted") also says a caught overflow there is not dependable behaviour to copy. This draft prefers
  `aborted`, and leaves copying Julia's overflow on known-undecidable queries as an open question.
- **Restrict types to the julia-sub fragment.** That rejects legal programs, and the fragment leaves out
  the diagonal rule, `Vararg` and distributivity, all of which dispatch relies on.

## Experiment

One session, no change to shipped code:

1. In a scratch copy of `reval` (the resolved-tree evaluator, `lower/specs/Reval.antt`), add a toy `try_catch`
   node and state fuel monotonicity (`mono`) for it with today's `Outcome`. It should fail; write down the
   counterexample (a body that runs out of fuel inside a catch-all). Then add `aborted` and prove `mono`.
2. Count every match on `unsupported` and `exhausted`, and every `Outcome` split, in specs and proofs.
   That count is the size of the real change.
3. Add `Verdict` at `dispatch/specs/Lib.antt` only, over an `is_sub` wrapped as total. Measure the lines
   changed in `dispatch-runs`, `dispatch-none` and `dispatch-ambiguous`, and check whether the Stage A
   "never gives up" lemma discharges them.

**Supports the proposal:** step 1 fails as predicted and passes with `aborted`; step 2's count is in the
low hundreds of lines; step 3's lemma discharges the dispatch claims with small edits. **Refutes or
reshapes it:** `mono` survives a toy `try` (then the argument is wrong); or the count runs into thousands
of lines (then a `catchable` flag may be the pragmatic first step); or `Verdict` forces rewrites of the
dispatch proofs (then `gave_up` should wait for M9's first layer).

## Decide by

**Before M10's first layer** for `aborted` and `raised`, and **before M9's first layer** for `Verdict`.
Today the change touches `Outcome`, the monad and a few dozen matches. Each M10 handler case written over
the old `Outcome` will need its proof redone, and every M9 query written to return `Bool` will need a
verdict threaded through it, including the dispatch claims.

## Open questions

- Should an abort have its own exit status, distinct from an uncaught Julia error?
- Is `StackOverflowError`'s depth (100,000, `eval/specs/EvalIr.antt:494`) meant to match Julia, or is it
  a resource limit that should abort?
- For type queries Julia itself loops on, copy Julia's `StackOverflowError` or abort?
- One fuel budget for a type query, or one shared with the run?

## Related proposals

- **RFC 02, the machine:** puts frames, handlers and the exception stack in the spec as data, so `throw`
  unwinds a list. `aborted` is what skips handlers there.
- **RFC 04, reference semantics and coverage:** the fuel and refinement theorems that `aborted` keeps
  true are the ones it wants to cover every form.
- **RFC 05, Stage B types:** the algorithmic spec of `<:` with type variables, where `Verdict` becomes
  necessary.

## Would become

An issue under M10 (#29), blocking its first layer, and a `Verdict` issue under M9 (#28), with a pointer
from #346. It may be worth an ADR, since it fixes what "unsupported" means for every later layer.
