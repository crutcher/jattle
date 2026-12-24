# RFC 01: Honest outcomes: aborts aren't exceptions, type queries can give up, exceptions are values

> **Verdict: revise.** 2026-12-23, Opus review of `7f00e9a` (cited lines rechecked on `origin/main` at
> `a2da323`; drift noted in the table at the end). Brief: [../reviews/01-honest-outcomes.md](../reviews/01-honest-outcomes.md).
>
> - **The diagnosis holds.** A catch-all `try` makes fuel monotonicity false: in a toy evaluator,
>   `no-mono-a` proves that no `mono` holds, from `try (1; 2) catch; 7 end` at fuels 2 and 3
>   ([reviews/01/toy](../reviews/01/toy/src/Lib.antt)). A handler that catches `unsupported` breaks SPEC's
>   "never with different behaviour".
> - **The draft overstated the problem.** `reval` already ends out of fuel with its own `starved`, and
>   `eval_ir` with `Result`'s `out_of_fuel`. Fuel reaches a handler through two places only: `eval zero` and
>   `eval_ir`'s `returned_from`, which turns a callee's `out_of_fuel` into the exception `exhausted`.
>   `unsupported` breaks no fuel law, only fidelity. SPEC's refinement claim stays provable; it stops
>   pinning down Julia's outcome.
> - **The `catchable` flag was rejected for a wrong reason.** With the test in the handler, `mono` has the
>   same proof as with `aborted` (`mono-c`, `mono-b`), and the proof fails without the test. Julia lowers
>   `catch` and `finally` to one `enter` handler, so the test sits in one rule, which M10 writes anyway, and
>   it touches no existing line. The draft's design touches 230 lines that build `unsupported`, 358 that
>   split an `Outcome` (203 of them in lowering's proofs) and 38 step and run splits.
> - **`Verdict` belongs to M9 (RFC 05), not here.** Stage A's `is_sub` is proved sound and complete, so
>   "never `gave_up`" holds by definition. The dispatch claims are stated over `applicable` and `beats`, so
>   they don't change either. Experiment step 3 isn't needed.
> - **Before adopting:** the proposal becomes the rule "Verne's limits are never caught", written as a
>   `catchable` test and an exception stack of `Catchable`s at M10's first layer. Fuel leaves the exception
>   channel inside calls together with #664 or #346, whichever lands first. A case the draft missed needs
>   the maintainer's answer: Verne's depth limit (100,000 calls) throws a catchable `StackOverflowError`
>   where Julia 1.14 still recurses (150,000 levels finish), so the review recommends treating it as a
>   limit too.
> - **Rechecked at `origin/main` `1bde1a2` after #864,** 2026-12-23, text only. `Outcome` is now facts'
>   `Step Exception Value` (`ok` and `thrown` are `done` and `stop` renamed), and the step monad is facts'
>   two-case `Step`, shared by `eval`, `eval_ir`, `reval` and lowering's run. The flag stands as written:
>   `Exception` and the fuel tunnel are unchanged. Point 3 now reads as a limit case in the stop type, as
>   `reval`'s `Stop` has `s_starved`; a third case in the step monad has become the expensive route. The
>   typed alternative got cheaper (305 `Outcome` splits, from 373), not enough to change the verdict.

*Scratch draft, 2026-12-23, against `main` at `7f00e9a`. Not a decision. Paths without a prefix are under
`crates/verne/`; line numbers are at `1bde1a2`, except in the review's table at the end, which is at
`7f00e9a`. Research behind it: the control report (R1–R2), the programs report (R1) and the types report
(R1), in `docs/frontier/research/`. Three of the nine research streams found the core problem on their
own. Revised by the review above; the experiment files are in `docs/frontier/reviews/01/`.*

## Context

Verne is Julia 1.14's core, written in Rattle (a verified language) with specs and proofs in AnTT. Each
Rattle function has a contract that equates its result with an AnTT spec function, so the specs are the
semantics a reader trusts. Programs run through lowering to IR and `eval_ir` (`eval/specs/EvalIr.antt`).
Lowering is proved against `reval` (`lower/specs/Reval.antt`), a tree evaluator over resolved code, and
`reval` against `eval` (`eval/specs/Eval.antt`), the older reference for M4's subset.

Milestones involved (`docs/SPEC.md:244-256`): **M7** functions and dispatch (landing now, #740), **M8**
heap, `String` and `Symbol`, **M9** parametric types (`where`, `UnionAll`, bounded type variables),
**M10** exceptions and text (`try`, `catch`, `finally`, `throw`). The parts touched: the `Exception` type
(`base/specs/Lib.antt`), `eval_ir`'s calls (`returned_from`, `out_of_calls`) and M10's handler, the fuel
proofs (`lower/proofs/EvalFuel.antt`, and #346 for `eval_ir`), and SPEC's interpreter section.

## Problem

Three things end a run early that are not Julia behaviour: running out of fuel, "not supported by Verne
yet", and Verne's call-depth limit. A fourth comes with M9: "the type checker gave up". Each evaluator
carries the first three differently:

| | `eval` (tree, M4) | `reval` (what lowering refines) | `eval_ir` (programs) |
|---|---|---|---|
| out of fuel | `thrown stack_overflow` (`Eval.antt:363`) | `starved`, its own case (`stop s_starved`, `Reval.antt:54`, `:547`) | `out_of_fuel`, its own `Result` (`EvalIr.antt:126-128`, `:476`); inside a call the exception `exhausted` (`:191`), turned back by `out_of_calls` (`:517`) |
| not supported | `thrown unsupported` | `threw unsupported` | `thrown unsupported` |
| depth limit | the fuel | none | `thrown stack_overflow` at 100,000 calls (`:491`, `:497`) |

| Bites at | What breaks |
|---|---|
| M10 (#29), the first `try`/`catch` | **Fuel.** A catch-all handler catches `exhausted` inside a call, so more fuel changes a finished result: fuel monotonicity (#346) is false for `eval_ir`, and lowering's `program-lowers`, which composes fuels through `eval-mono`, has no `eval_ir` counterpart to lean on. SPEC's refinement claim ("for some fuel `specs.eval` returns the same outcome") stays provable, since `run` is `specs.eval` at its fuel by contract, but it no longer pins down Julia's outcome: an outcome reached only because fuel ran out counts as refining. |
| M10 | **Fidelity.** A handler around something Verne doesn't support carries on where Julia does something else: `try x = 12345678901234567890123 catch; println("caught") end` prints nothing in Julia (an `Int128` literal) and would print `caught` in Verne (a wide literal is unsupported, #293). The same holds for the depth limit: Julia 1.14 finishes 150,000 levels of `f(n) = n == 0 ? 0 : 1 + f(n - 1)`, and Verne would throw a `StackOverflowError` at 100,000 that a `try` catches. Both break SPEC's "never with different behaviour". Neither touches a fuel law. |
| M9 (#28), bounded type variables | A total `is_subtype` needs a budget, and `Bool` can't say it ran out. Answering `false` silently changes dispatch and `more_specific`, which *negates* `<:`. This half is RFC 05's (see Proposal 6). |
| M10 | `throw(42)` and user exception structs can't be expressed: `thrown` carries a closed spec enum. |

The fuel problem is two places wide (`eval zero` and `returned_from`); the fidelity problem is every
handler, and M10 will write exactly one.

## Evidence

Each item says whether it was rechecked (for the draft, for its revision, or by the review on 2026-12-23)
or comes unchecked from a research report.

- **Verne's limits are `Exception`s.** `base/specs/Lib.antt:107-143` defines `Exception`, which includes
  `stack_overflow` (`:117`), `unsupported` (`:119`) and `exhausted` (`:125`, "the interpreter's fuel ran
  out inside a call"). *Rechecked by the review, and at `1bde1a2`* (unchanged by #864).
- **Two evaluators already keep fuel apart.** `reval`'s `Flow` is facts' `Step Stop Value`, and `Stop` has
  `s_starved` (`lower/specs/Reval.antt:49-57`; `starved = stop s_starved`, `:74-75`;
  `reval zero c r s = (starved, s)`, `:547`). `eval_ir`'s `Result` is `finished Outcome | out_of_fuel`
  (`EvalIr.antt:126-128`; `run_from_with … zero … = (out_of_fuel, m)`, `:476`). The CLI ends such a run
  with `ran_out` (`cli/specs/Lib.antt:48-49`). *Rechecked by the review, and at `1bde1a2`.*
- **The tree evaluator reports fuel as a Julia error.** `eval/specs/Eval.antt:363`:
  `eval zero e s = (thrown stack_overflow, s)`. Lowering's proof joins the two conventions at
  `OutRel (thrown x) rv.starved = x ≡ stack_overflow` (`lower/proofs/Front.antt:481`). *Rechecked.*
- **IR calls tunnel fuel through an exception.** `run_callee` maps a callee's `OutOfFuel` to
  `Exception::Exhausted` (`eval/src/eval_ir.rt:565`; spec `returned_from`, `EvalIr.antt:188-192`, which
  gives `stop exhausted`), and `out_of_calls` turns `finished (thrown exhausted)` back into `out_of_fuel`
  at the top (`EvalIr.antt:516-518`; `eval_ir.rt:920`, `:938`). At depth zero `runner` returns
  `thrown stack_overflow` (`EvalIr.antt:497`). *Rechecked, and at `1bde1a2`.*
- **The fuel proof leans on "everything propagates".** `lower/proofs/EvalFuel.antt:1-3`: "Every form
  passes an exception out, so a part that ran out would make the whole run out." Its `Mono` premise is
  `isov (ev x s).0 ≡ false`, with `isov (thrown stack_overflow) = true` (`:18-28`). A `try` that catches
  the marker makes the sentence false. *Rechecked.*
- **The step monad has two cases, and they are `Outcome`'s.** The step is facts' `Step`
  (`crates/rattle/facts/lemmas/State.antt:17-19`, `done` and `stop`), with `Exception` as the stop since
  #838 (`eval/specs/Monad.antt:12-13`). Since #864 `Outcome` is `Step Exception Value`
  (`base/specs/Lib.antt:185-190`), whose `ok` and `thrown` are `done` and `stop` renamed (`:23-24`), so
  there is no `lift` any more, and the same `Step` carries `reval`'s flow (`lower/specs/Reval.antt:56-57`)
  and lowering's run. *Rechecked at `1bde1a2`.*
- **Julia has one handler.** On 1.14.0-rc1, `Meta.@lower try; f() finally; g() end` gives `enter #4`, and
  block 4 runs `g()`, then `Base.rethrow()`; `try … catch e` gives the same `enter`, with
  `Expr(:the_exception)` and `pop_exception`. So `catch` and `finally` are one IR mechanism, and whatever
  a handler skips, `finally` skips too. *Rechecked by the review.*
- **Truncation is tested, not stated.** `tests/conformance/run_check/src/lib.rt:65-76`: a program in
  `unsupported/` must give its `.refused` file exactly, the output so far and then the refusal. SPEC.md
  doesn't state it. *Rechecked by the review.*
- **Verne's depth limit isn't Julia's.** `EvalIr.antt:488-491`: 100,000, "which a 1 GiB stack (the binary's
  session thread) allows with margin". On 1.14.0-rc1, `f(n) = n == 0 ? 0 : 1 + f(n - 1)` returns at
  `n = 150000` and throws `StackOverflowError` at `1000000`, natively and with `--compile=min`
  (`reviews/01/depth.jl`). SPEC.md:214-215 calls it "`StackOverflowError` at a stated depth limit".
  *Rechecked by the review.*
- **Type queries return `Bool`.** `is_sub`, `fast_sub` and `more_specific` appear on 202 lines of AnTT
  under `crates/verne/` (177 in `types`, 17 in `eval`, 8 in `dispatch`); 216 with the Rattle names
  `is_subtype` and `is_subtype_fast` too, 378 with the Rattle code. `dispatch` and `eval` (`Ambiguity`,
  `Closest`, `Reflect`) use them; `ir` doesn't. Dispatch's claims `dispatch-runs`, `dispatch-none` and
  `dispatch-ambiguous` are in `dispatch/lemmas/Dispatch.antt`, ledger rows in `dispatch/PROOFS.md:8-10`.
  *Rechecked by the review; the draft's "244 lines" and "`ir`" corrected.*
- **Stage A's `is_sub` can't give up.** It is proved sound and complete for `subtype`
  (`types/PROOFS.md`, `types.is_sub-sound`, `types.is_sub-complete`), with a bound of `deep store` steps
  (`types/specs/Atoms.antt:310-311`). *Rechecked by the review.*
- **`more_specific` negates `<:`, in both.** Verne: `not (od …) && not (is_sub store ds b a) && (is_sub
  store ds a b || ms …)` (`types/specs/Specific.antt:369-372`). Julia: `if (jl_subtype(b, a)) return 0;`
  before `jl_subtype(a, b)` (`src/subtype.c:7820-7831` at `v1.14.0-rc1`). A false "no" from the first
  query lets the rest answer "more specific". *Rechecked by the review.*
- **Julia's own subtyping loops, and so do its dispatch and method definition.** On 1.14.0-rc1, the PLDI
  2024 gadget ([reviews/01/gadget.jl](../reviews/01/gadget.jl); `Theta` and `Kappa` are the paper's
  footnotes 6 and 7, with its `Pair` written `P`; `Neg(T) = Ref{>:T}` is its Fig. 9 translation of a
  negated type, `∃⟦τ⟧<:α. Neg⟨α⟩`, with `Ref` as the invariant constructor):
  ```julia
  struct P{A,B} end
  Neg(T) = Ref{>:T}
  Kappa(T) = P{Y, <:Neg(Y)} where Y>:T
  const Theta = P{Z, <:Neg(Kappa(Z))} where Z
  r = try Kappa(Theta) <: Theta catch e typeof(e) end
  ```
  prints `Warning: detected a stack overflow; program state may be corrupted, so further execution
  might be unreliable.` and then `StackOverflowError`. So do a call `f(Ref{Kappa(Theta)}())` against a
  method `f(::Ref{<:Theta})`, and defining a second method `g(::Ref{Kappa(Theta)})` beside
  `g(::Ref{<:Theta})`, as the paper's §4 says; each is caught by a `try`. Julia's specificity isn't an
  order either: the same probe finds a three-method cycle, `(true, true, true)`. *Rechecked by the review.*
- **Undecidability.** Belyakova, Chung, Tate and Vitek, *Decidable Subtyping of Existential Types for
  Julia* (PLDI 2024, https://doi.org/10.1145/3656421), Theorem 4.1, by reduction from System F≤ᴾ. The
  decidable fragment julia-sub leaves out distributivity of tuples, the diagonal rule, nominal
  inheritance, variadic tuples, plain-bits values and singleton types (§3), and `Theta` isn't in it (§5).
  *Rechecked by the review against the extended version.*
- **Rendering is outside the evaluator.** Uncaught errors are rendered by `render_uncaught`
  (`cli/specs/Lib.antt:359`), after the run. Julia's `showerror` is an ordinary method that user code can
  extend: on 1.14.0-rc1 a program's `Base.showerror(io::IO, ::MyError)` gives
  `ERROR: LoadError: custom text from the program` for an uncaught `MyError()`
  ([reviews/01/showerror.jl](../reviews/01/showerror.jl)). So rendering must move into the evaluator or
  the prelude by M10/M11. *Rechecked.*

## Proposal

```
catchable : Exception → Bool                         -- false for exhausted, unsupported, Verne's stack_overflow
Catchable = (e : Exception) × (catchable e ≡ true)   -- what a handler binds, and the exception stack holds
Result    = finished Outcome | out_of_fuel           -- eval_ir's, as today; a callee's out_of_fuel passes up as itself
Exception gains: raised Value                        -- at M10, for `throw(42)` and `throw(MyError(...))`
```

1. **The rule.** SPEC.md's interpreter section gains a sentence: Verne's limits (running out of fuel, a
   construct Verne doesn't support, its depth limit) are never caught. A program that meets one stops
   there, with the output so far and Verne's own message, as `run_check`'s `Refuses` already requires of
   unsupported programs.
2. **The handler.** M10's `enter` takes a `stop e` only when `catchable e`; any other passes out. The
   handler pushes a `Catchable` on the exception stack, and `the_exception`, `current_exceptions` and
   `rethrow` read only that stack, so no reader can get a limit by construction. Since Julia lowers
   `finally` to the same handler, a limit runs no `finally`, which is what keeps the output a prefix of
   Julia's: a `finally` that prints would print something Julia never reaches. `catchable` lists the
   limits and ends `catchable other = true`, so a new Julia exception is catchable by default.
3. **Fuel inside calls.** `returned_from` passes a callee's `out_of_fuel` up as itself, not as
   `stop exhausted`, and `out_of_calls` goes. That needs a limit case beside the exception in the step's
   stop type, as `reval`'s `Stop` has `s_starved` beside `s_threw` (`lower/specs/Reval.antt:49-54`, since
   `863a13f`), or RFC 02's machine, where calls don't nest. A third case in the step monad is now the
   expensive way: since #864 it would be a third constructor of facts' `Step`, which is `Outcome` too and
   is shared by `eval`, `eval_ir`, `reval` and lowering's run. Do it with #664, which changes
   `run_from_with`'s result anyway, and state #346 for `eval_ir` on `Result`'s `out_of_fuel` with no
   exception in its premise. Until then, `catchable exhausted = false` keeps `mono` true (the toy's
   `mono-c`).
4. **The tree evaluator,** only if it gets `try` (RFC 04 decides whether it does): `eval zero` returns a
   case of its own, as `reval`'s `starved`, and `OutRel`'s third clause (`Front.antt:481`) becomes
   `starved` to `starved`. Then `stack_overflow` is only ever the depth limit.
5. **Values as exceptions.** Add `raised Value` and a total `reify : Defs → Exception → Value`, the only
   reader at `catch`. Built-in exceptions become instances of seeded struct types (#740 brought
   `instance`) when M10 needs fields (`e.args`, `e.var`). Names need `Symbol` (on `main` since #813) and
   messages need `String` (M8), so `reify` is faithful only after M8. `thrown : Value` can replace the
   enum later, if `reify` is the only reader.
6. **`Verdict` moves to RFC 05.** It is three-valued (yes, no, gave up) and starts with Stage B's
   `is_subtype` at M9's first layer. Stage A keeps `Bool`; its lift into `Verdict` is `yes` or `no`, so
   "never `gave_up`" holds by definition. What this RFC adds there: a `gave_up` is a limit, so it is
   `catchable … = false` (or a run-level abort, after point 3), never `false`. A give-up on any one method
   table entry makes the whole dispatch give up, rather than silently dropping the entry.

## Alternatives

- **The draft's `aborted Abort` in `Outcome`,** with `unsupported` and `exhausted` moved out of
  `Exception`. The type then enforces what the `Catchable` stack enforces at the one reader. Measured
  cost (`reviews/01/count.py` at `7f00e9a`): 230 lines build `unsupported`, 358 split an `Outcome` (203 in
  lowering's proofs, 72 in `eval`'s Rattle code), 19 split the step monad and 19 a `Result`; only 27 examine
  a limit as a case. Rerun at `1bde1a2`, after #864: 305 lines split an `Outcome` (373 at `4b500b9`;
  `eval`'s specs 42 to 17, lowering's proofs 207 to 169), the Rattle code's splits are unchanged (78 in
  `eval`, 11 in `lower`), and 286 build `unsupported` (287 at `4b500b9`; the script counts 269, missing
  the 17 that `c5db9f9` respelled from `fail unsupported` to `stop unsupported`). Cheaper, but still
  hundreds of lines against the flag's handful. `tools/python/split_default_arms.py` (on `main`, #812)
  reshapes generated default-arm proofs when a type gains a constructor, which helps with the Rattle side
  but not with the hand-written `Outcome` splits in `Front.antt` and `Refine.antt`. Worth it only if
  exceptions get readers that can't take a `Catchable`.
- **`aborted` in the run result and the step monad, not in `Outcome`.** That is point 3 for fuel. For
  `unsupported` it changes the builtins too, which return an `Outcome` (`eval/specs/Builtins.antt`; 99
  lines in `eval`'s specs build `unsupported` at `1bde1a2`, 74 at `7f00e9a`), and their contracts. Since
  #864 the step's result and `Outcome` are one type, so "not in `Outcome`" means point 3's limit case in
  the stop type.
- **`thrown : Value` now.** Cleanest, but it touches every builtin contract and waits on seeded exception
  types and `String`.
- **Map a type `gave_up` to Julia's `StackOverflowError`** (the types report's suggestion). That copies
  Julia where Julia itself overflows. But where Verne's budget runs out on a query Julia answers, it turns
  a Verne limit into catchable Julia behaviour. Verne can't put the error where Julia does either: Julia
  overflows when the second method is *defined* (`gadget.jl define`), while Verne's dispatch compares
  methods only at a call. Julia's own warning ("program state may be corrupted") says a caught overflow
  there is not dependable behaviour to copy.
- **Restrict types to the julia-sub fragment.** That rejects legal programs, and the fragment leaves out
  the diagonal rule, `Vararg` and distributivity, all of which dispatch relies on.

## Experiment

Run by the review, 2026-12-23. Files in `docs/frontier/reviews/01/`.

1. **`mono` with a toy `try`** ([toy/src/Lib.antt](../reviews/01/toy/src/Lib.antt), a standalone AnTT
   project, `antt check --no-cache src`: 30 declarations admitted). The evaluator has `eval`'s shape:
   nesting fuel, a sequence, a `try`/`catch`. *Measured:*
   - A, today's types with a catch-all handler: `no-mono-a` proves `¬ mono` from
     `try (1; 2) catch; 7 end`, which gives 7 at fuel 2 and 2 at fuel 3.
   - B, the draft's `aborted`: `mono-b` proved.
   - C, today's types with `catchable exhausted = false` in the handler, which still catches
     `unsupported`: `mono-c` proved, with B's proof.
   - Planted: C without the test, and B with a handler that also takes `aborted`, are both refused; so is a
     wrong value for the counterexample.

   The same counterexample in `eval_ir`, once M10's handler exists and if it catches everything:
   `g(n) = n == 0 ? 0 : g(n - 1)`, then `r = try g(1000) catch; -1 end` and `println(r)`. With little fuel,
   the innermost call runs out, `returned_from` makes it `stop exhausted`, and the program prints `-1`;
   with enough, it prints `0`. Both are finished runs.
2. **The size of the draft's change** (`count.py`, by crate and kind of file):

   | crate | build `unsupported` | examine a limit | split `Outcome` | split step | split `Result` |
   |---|---|---|---|---|---|
   | base (Rattle, specs) | 1 | 15 | 8 | 0 | 0 |
   | cli (Rattle, specs) | 1 | 7 | 11 | 0 | 0 |
   | eval specs, lemmas, proofs | 75 | 1 | 46 | 15 | 3 |
   | eval Rattle (tests) | 97 (21) | 2 | 72 | 4 | 9 |
   | lower proofs | 3 | 2 | 203 | 0 | 0 |
   | lower specs, Rattle (tests) | 28 (4) | 1 | 18 | 0 | 5 (2) |
   | **all** | **230** | **28** | **358** | **19** | **19** |

   Lines, by pattern, comments left out; one "examine" hit is lowering's own `unsupported` helper, which
   emits `unreachable`. On `origin/main` (`a2da323`) the totals are 239, 28, 366, 19 and 19; at
   `1bde1a2`, after #864, 269, 28, 305, 21 and 19. The script predates `stop` (`c5db9f9`), so the first
   misses 17 lines spelled `stop unsupported` (286 in all). *Forecast from it:* the draft's design edits
   about 600 existing lines, most of them case splits in proofs, against a handful for this revision.
3. **`Verdict` at dispatch:** not run. The dispatch claims are stated over `applicable` and `beats` and
   don't depend on `is_sub` being exact, and Stage A's `Verdict` would be a lift of a `Bool`, so the lemma
   is definitional and the claims are unchanged. Stage B's restated claims are already in #28's plan
   ("Specificity and dispatch extended to Stage B, with their claims restated"); measure them there.

**Read against the draft's criteria:** step 1 failed with today's `Outcome` and passed with `aborted`, as
predicted, but it passed just as well with the flag, so it doesn't choose between them. Step 2's count is
in the high hundreds, not the low hundreds; by the draft's own rule that makes the flag the pragmatic first
step. Step 3's question answers itself, and `Verdict` waits for M9.

## Decide by

- **The rule and the handler (points 1-2): at M10's first layer, in the same change as `enter`.** The
  handler is new code, so writing the test with it costs nothing, and deciding earlier saves nothing. The
  cost of deciding later is real but narrow: a handler written without the test makes the M10 proofs over
  it wrong, and #346's `eval_ir` half false.
- **Fuel inside calls (point 3): when #664 or #346's `eval_ir` half is taken up, whichever is first.**
  Both are open now and both reshape `returned_from`. Stating #346 with `exhausted` in its out-of-fuel
  premise, and changing it later, is the one cost that grows before M10.
- **The depth limit: before M10's first layer,** because it decides `catchable stack_overflow`.
- **`Verdict`: at M9's first layer, with RFC 05.**

## Open questions

- **Verne's depth limit:** catchable `StackOverflowError` (a stated difference, as SPEC.md:214-215 has it
  now), or a limit (`catchable stack_overflow = false`)? The review recommends a limit: Verne can't match
  Julia's depth, which depends on frame sizes and the thread's stack. An uncaught one would still print
  Julia's text and exit 1, so only catching it changes.
- Should an abort have its own exit status? Today a run out of fuel and an uncaught `unsupported` both exit
  1, as an uncaught Julia error does (`cli/specs/Lib.antt:484-487`).
- Should SPEC.md state truncation (a limit stops the run with the output so far), which `run_check` tests?
- One fuel budget for a type query, or one shared with the run (RFC 05, and #664)?

## Related proposals

- **RFC 02, the machine:** puts frames, handlers and the exception stack in the spec as data, so `throw`
  unwinds a list. A limit skips the handlers (RFC 02's point 3) and needs nothing else: in one `run` loop
  an abort is the loop stopping, so point 3 here becomes a `run` result next to `Done` and `Blocked`, with
  no case added to the step monad. The two compose. RFC 02's follow-up item 3 (branch `rfc/02`) runs
  `eval_ir_in` on the machine, with one budget that runs out at the run's level, and deletes `runner` and
  `run_callee`; `returned_from`'s `stop exhausted` and `out_of_calls` go with them. That is point 3 here.
- **RFC 04, reference semantics and coverage:** decides whether `eval` gets `try`; point 4 applies only
  then. The fuel and refinement theorems that the rule keeps true are the ones it wants to cover every form.
- **RFC 05, Stage B types:** the algorithmic spec of `<:` with type variables, where `Verdict` becomes
  necessary. With this revision `Verdict` is RFC 05's: its decide-by line "`Verdict`: before M9, with RFC
  01" should read "at M9's first layer", and its summary of RFC 01 should drop `Verdict`. A case of what
  `Verdict` is for: the Julia patch for #540 (branch `verne/tuple-union-soundness`) gives up when its
  union search passes 4,096 choices on the left, and then answers `false` ("Beyond them the answer is
  `false`", in its design note's limits). That is a type query giving up as "no".
- **RFC 06, inference as semantics:** maps `specs.infer`'s `none` to `aborted unsupported`. Under this
  revision that is `thrown unsupported`, uncatchable, or a run-level abort after point 3. RFC 06's
  follow-up chose `thrown unsupported`, not a run-level abort.
- **RFC 11, proofs about programs:** relies on limits not being catchable; the rule gives that.
- **The index** (`docs/frontier/README.md`, headline 1) should say that fuel is already separate in `reval`
  and at `eval_ir`'s top level, and that the `Bool` half moves to RFC 05.

## Would become

An issue under M10 (#29), blocking the handler's layer: "Verne's limits are never caught: `catchable`, an
exception stack of `Catchable`s, and SPEC's sentence". A comment on #664 and #346: pass a callee's
`out_of_fuel` up as itself, and state `eval_ir`'s monotonicity without `exhausted`. A question on the
depth limit, with the `decision` label. `Verdict` goes with RFC 05's issue under M9 (#28). An ADR may be
worth it, since the rule fixes what "unsupported" means for every later layer.

## Review: claims checked

Against `7f00e9a` and Julia 1.14.0-rc1 (`julia +1.14.0-rc1` through juliaup, source at tag
`v1.14.0-rc1`), 2026-12-23. "Main" lines are `origin/main` at `a2da323`. The table stays as checked; the
text above cites lines at `1bde1a2`.

| # | Claim (draft) | Verdict | Evidence |
|---|---|---|---|
| 1 | `Exception` is `base/specs/Lib.antt:95-125`, with `stack_overflow` `:105`, `unsupported` `:107`, `exhausted` `:113` | partly | Constructors at `:105`, `:107`, `:113` confirmed; the type runs to `:128` (`type_error_in`). Main: `:100-136`, `:110`, `:112`, `:118`, and a new `field_error` (#815). |
| 2 | Verne's semantics has one failure channel, `thrown Exception` | wrong | `reval`'s `Flow.starved` (`lower/specs/Reval.antt:45`, `:424`); `eval_ir`'s `Result.out_of_fuel` (`eval/specs/EvalIr.antt:112-114`, `:476`); the CLI's `ran_out` (`cli/specs/Lib.antt:48-49`). Only `eval` and calls inside `eval_ir` put fuel in `Exception`. |
| 3 | `eval zero e s = (thrown stack_overflow, s)`, `eval/specs/Eval.antt:349` | confirmed | Same line on main. |
| 4 | `runner` gives `thrown stack_overflow` at depth zero, `EvalIr.antt:500` | confirmed | Main `:473`. |
| 5 | `run_callee` maps `OutOfFuel` to `Exhausted`, `eval/src/eval_ir.rt:625` | confirmed | Also the spec's `returned_from` (`EvalIr.antt:181`) and back by `out_of_calls` (`:520`; `eval_ir.rt:960`, `:978`). Main: `eval_ir.rt:564`, `EvalIr.antt:493`. |
| 6 | `lower/proofs/EvalFuel.antt:1-3`: "Every form passes an exception out…" | confirmed | Verbatim; `Mono` and `isov` at `:18-28`; used by `Front.antt:29`, `:2174`, `:2186` (`program-lowers`). |
| 7 | `eval/specs/Monad.antt:35` lifts an `Outcome` with exactly `ok` and `thrown` | confirmed | `lift` at `:34-35`; `Step` is `done`/`fail` (`:12-14`). |
| 8 | A catch-all handler catching `exhausted` makes fuel monotonicity false | confirmed | Toy `no-mono-a` (`reviews/01/toy/src/Lib.antt`), checked with `antt check --no-cache`; `eval_ir` counterexample in Experiment 1. |
| 9 | …and with it SPEC's refinement claim | partly | SPEC.md:212-213 quoted faithfully. The claim stays provable (`run` is `specs.eval` at its fuel by contract); what breaks is its meaning and the composition of fuels (#346's stated reason; `program-lowers` uses `eval-mono`). |
| 10 | A handler around an unsupported builtin breaks "never with different behaviour" | confirmed | SPEC.md:266-267 quoted faithfully. Example: an `Int128` literal (#293) in a `try`. It breaks no fuel law: toy C catches `unsupported` and `mono-c` holds. |
| 11 | Julia's subtyping is undecidable (PLDI 2024) | confirmed | Paper's Theorem 4.1 (extended version); omissions in §3. |
| 12 | The probe is the PLDI 2024 gadget | confirmed | `Theta`, `Kappa` are footnotes 6-7 with `Pair`→`P`; `Neg(T) = Ref{>:T}` matches Fig. 9's negative negation. The §4 listing didn't extract from the PDF, so `Neg`'s spelling there is unseen. |
| 13 | On 1.14.0-rc1 the gadget prints the warning and `StackOverflowError` | confirmed | Rerun: `Warning: detected a stack overflow; …` then `Ghelli gadget => StackOverflowError`. Also through dispatch and method definition (`gadget.jl dispatch`, `define`). |
| 14 | The same probe finds a specificity cycle `(true, true, true)` | confirmed | Rerun: `cycle (true, true, true)`. |
| 15 | `more_specific` negates `<:` | confirmed | Verne `types/specs/Specific.antt:371`: `not (is_sub store ds b a)`. Julia `src/subtype.c:7826` at the tag: `if (jl_subtype(b, a)) return 0;`. |
| 16 | A false "no" changes `union_of` (printing, `===`) and `intersect` (a missed ambiguity) | not checked | M9 behaviour; `union_of` rests on `is_subtype` (`types/PROOFS.md`, `types.union_of`), `intersect` is `types/specs/Meet.antt:119`. Left to RFC 05. |
| 17 | `is_sub`, `fast_sub`, `more_specific` on 216 lines of AnTT (378 with Rattle) | partly | Those three names (`git grep -w`): 202 AnTT lines (types 177, eval 17, dispatch 8), 257 with Rattle. 216 and 378 also count `is_subtype` and `is_subtype_fast`. |
| 18 | `dispatch`, `eval` (`Ambiguity`, `Closest`, `Reflect`) and `ir` depend on them | partly | `dispatch` and `eval` (also `eval/proofs/Closest.antt`, `Invariants.antt`); no file under `ir/` names them. |
| 19 | Dispatch's three claims are in `dispatch/lemmas/Dispatch.antt`, ledger `dispatch/PROOFS.md:8-10` | confirmed | `dispatch-runs` at `:135`; rows 8-10. |
| 20 | `render_uncaught` is `cli/specs/Lib.antt:353` | confirmed | Main `:359`. |
| 21 | Julia's `showerror` is an ordinary method user code extends | confirmed | `reviews/01/showerror.jl`: `ERROR: LoadError: custom text from the program`, exit 1. |
| 22 | `throw(42)` and user exception structs can't be expressed | confirmed | `Exception` is a closed `data` (`base/specs/Lib.antt:95-128`); no constructor carries an arbitrary thrown value. |
| 23 | `StackOverflowError`'s depth is 100,000, `EvalIr.antt:494` | confirmed | Main `:467`. Julia 1.14 finishes 150,000 levels (`depth.jl`). |
| 24 | After the change, `stack_overflow` means only Julia's stated depth limit | wrong | The limit is Verne's, chosen for a 1 GiB stack (`EvalIr.antt:491-492`); Julia's is deeper and not fixed. |
| 25 | An abort runs no `finally` | confirmed (design) | Julia lowers `finally` to the `enter` handler plus `rethrow()` (`Meta.@lower`), so skipping handlers skips `finally`, and the output stays a prefix of Julia's. |
| 26 | The CLI can still print the trace after an abort | confirmed | `ran_out` keeps the trace (`cli/specs/Lib.antt:48-49`, `stdout_of`); `run_check`'s `Refuses` checks output up to the refusal. |
| 27 | A `catchable` flag: no proof forces handlers to test it | wrong | `mono` forces it: toy C's proof is refused without the test (planted). Julia's IR has one handler, so the test is one rule; a `Catchable` exception stack types it. |
| 28 | Stage A gets "never `gave_up`", so existing claims survive unchanged | confirmed, trivially | `types.is_sub-sound` and `types.is_sub-complete` (`types/PROOFS.md`); the dispatch claims are over `applicable`/`beats` (`dispatch/specs/Lib.antt`). |
| 29 | `reify` is total; #740 brings structs | partly | `instance` exists (`base/specs/Lib.antt`, `Value`); names need `Symbol` (main, #813), messages `String` (M8). |
| 30 | julia-sub leaves out the diagonal rule, `Vararg` and distributivity | confirmed | Paper §3 (also nominal inheritance, plain bits, singletons). |
| 31 | Today the change touches `Outcome`, the monad and "a few dozen matches" | wrong | 230 lines build `unsupported`, 358 split `Outcome`, 38 split the step monad or `Result`; 27 examine a limit (`count.py`). |
| 32 | Milestones at `docs/SPEC.md:244-256` | confirmed | M0 at `:244` to M12 at `:256`. |
| 33 | #346 is fuel monotonicity, open | confirmed | `gh issue view 346`: "eval: fuel monotonicity for specs.eval and specs.eval_ir", open, under #336. |
| 34 | Decide by: before M10's first layer | partly | Right for the handler rule; the fuel tunnel is decided sooner, by whichever of #664 and #346 lands first. |
| 35 | Three of nine research streams found the problem independently | not checked | About the research process, not the code. |
