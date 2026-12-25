# B2: what do handlers cost in proofs?

Spike for RFC 02 (#921, #1637), 2026-12-25, on `spike/rfc02-b4`. The question: do Verne's two real evaluators still
agree, exactly, when a program can catch, and is it proved that no limit is ever caught?

**Not for building on:** a spike's branch. What is proved and what isn't is said below.

## The forecast

Written after reading the specs, the lemmas, B1's and B4's code and the proved model, and before any proof. It isn't
changed afterwards; the results stand beside it.

**Before:** `eval` on `b33144ae` checks in 28.7 s after an edit (its typing, theorem and tests; load 9 to 12).

**The shape we expect to prove**

- `catch_in : Exception → MS Machine ℕ`: done with the catch block's statement, or stopped with what leaves the
  activation. It is an ordinary step of the shared monad.
- The recursion changes in one place: `run_from_with` runs `caught (step …)`, where a throw that is caught *is a
  jump*. So a catch costs the fuel of the statement that threw, on both.
- The machine's nine ends with a throw become one function, `raised`, then `unwind` over the callers.
- `lifted k (stopped (thrown y) m)` becomes `unwind y k m`. The statement of the theorem stays.

**Lines, added and removed, for each file**

| File | Lines |
|---|---|
| `base` (`raised`): spec and code | 20 |
| `ir` (four statements): spec, code, proofs, with the checker as weak as in B1 | 70 |
| `types` (six declarations with fields): spec and proofs | 100 |
| `eval/specs/Process.antt` | 25 |
| `eval/specs/EvalIr.antt` | 200 |
| `eval/lemmas/Laws.antt` (new: `catch_in`'s laws) | 120 |
| `eval/lemmas/Machine.antt` | 150 |
| `eval/lemmas/Agree.antt` | 130 |
| `eval/lemmas/Trace.antt` | 110 |
| `eval/src`: contracts, and code that has to change | 120 |
| `eval/proofs` | 150 |
| **For all** | **about 1,200**, where the handlers page guessed 400 for `eval` |

**The hardest lemma:** `call-deep` in `Agree.antt`. The caller of a callee that threw no longer stops, so its two
`thrown` arms need the whole induction hypothesis for the caller, as the `ok` arm does now. Second, among the code's
contracts: `uncaught`, which dispatches again and changes the store.

**Time:** `eval` checks in under 45 s after an edit.

**What would change a working answer**

| Result | Answer |
|---|---|
| The two agree only up to something, or only if both finish | 1: the weaker rule comes now, not when a feature forces it |
| A handler can take a limit in one evaluator, or the proof needs a limit to be catchable | 3 |
| `catch_in` can't be one function for both, or needs the callers | 4 |
| `reify` reads something that the two evaluators don't share when they catch | 5: the exceptions would be made at the throw |
| `s_eval_ir-flat` fails, so that lowering's theorem has to be stated again | the order of the layers: `lower` moves with the evaluators, and isn't a layer of its own |

**Bugs we expect the proofs to refuse:** a caught limit, a handler that runs twice, a catch that keeps the newer world
(all by `catch_in`'s laws, not by agreement); the caller restored after the delivery and a handler skipped in the
recursion (by agreement or the code's contracts). **Only a program shows** a wrong value made by `reify`.

## Results

**Verdict: keep the design. Exact agreement survives,** with its statement unchanged: `s_run_program ≡ run_program`
and `s_eval_ir_in ≡ eval_ir_in`, the same result and the same process, now for programs that catch, rethrow and unwind
through callers. No limit is ever caught, on either evaluator. `eval`, `ir`, `types` and `base` build proved, with
no axiom, no `unproved` and no contract weakened. `lower` doesn't build yet, and so `cli` doesn't either.

### Against the forecast

Lines added and removed, against `spike/rfc02-b4`, whose code was there but unproved.

| File | Forecast | Result |
|---|---|---|
| `base` | 20 | 13 |
| `ir`, with the checker of step 7 | 70, without it | 139 |
| `types` | 100 | 102 |
| `eval/specs/Process.antt` | 25 | 24 |
| `eval/specs/EvalIr.antt` | 200 | 300 |
| `eval/lemmas/Laws.antt` (new) | 120 | 190 |
| `eval/lemmas/Machine.antt` | 150 | 291 |
| `eval/lemmas/Agree.antt` | 130 | 203 |
| `eval/lemmas/Trace.antt` | 110 | 101 |
| `eval/lemmas/Walk.antt` | not foreseen | 29 |
| `eval/src` | 120 | 536 |
| `eval/proofs`, a new `Handlers.antt` with them | 150 | 120 |
| **For all** | **1,200** | **about 2,050** |
| `eval`'s check after an edit | under 45 s | 32.0 s, from 28.7 s (one run each; load 22 after, 9 to 12 before) |

`eval/src` is mostly B4's code written again so that each piece has a contract. The handlers page's 400 lines for this
layer compare with **1,800** in `eval` alone, counted from `main`'s side (`b33144ae`).

**The hardest lemma** wasn't `call-deep`. It went through once a throw had a lemma of its own (`raise-reach`) and what
leaves a callee was shown to be such a throw (`throw-deep`). The most text went into the machine's measure
(`unwind-weight`) and into moves above a stack (`unwind-above`). No obstacle needed three attempts.

**What made it small:** in the recursion a caught throw *is a jump* (`caught`), so `run_from_with` changed in one place.
On the machine, `unwind` recurs from the outermost caller inwards (`under`), so `unwind-above` is a plain induction.

**Behaviour is unchanged:** all 62 cases of B1 and B4 are right with every amount of fuel from 0 to 79; `eval`'s tests
pass; 1,094 runs of the conformance programs, on both evaluators, are the same as B4's binary gives.

### What refuses which bug

[plants.py](plants.py) plants 21 bugs. Seventeen are in the spec, so that both evaluators may share them.

| Bug in the spec | Refused by |
|---|---|
| **The depth limit is caught** | the laws only (`overflow-ends`): both evaluators would agree on it |
| **Running out of fuel is caught** | agreement (`throw-deep`): the two run out in different ways |
| **A handler stays open, so it runs twice** | the laws only (`catch-is`) |
| The outermost handler catches; the value has the handler's world | the laws only (`catch-is`) |
| A catch keeps the newer world | the laws only (`catch-parts`) |
| **The caller is restored after the delivery** | `returned_to-stop`, `returned_to-after` |
| **A handler is skipped in the recursion** | `run_from-step` |
| The machine's callers don't catch, or one that catches has more fuel | the measure and agreement (`unwind-one`) |
| `rethrow()` or `rethrow(e)` leaves the old exception; `rethrow(e)` throws the wrong one | the laws only |
| `pop_exception` or `leave` takes one too many | the laws only |
| A `DivideError` has another type | the laws only (`reported-reify`) |
| **A `MethodError` loses its arguments** | **nothing: only a program shows it** |

- **Four in the code alone** (a caught limit, a handler left open, the late restoring, a handler skipped in the
  recursion) are each refused by the contract of the function they are in.
- **Three got past my first laws:** the newer world, and both for `rethrow(e)`. The first law of a catch was stated
  through `handling`, where the bug was. `catch-parts` and `rethrow-other` were added for them.
- `returned_to-stop` and `run_from-step` restate the definition, so they fail before agreement is reached. That
  agreement itself would refuse those two is from reading (`value-deep`, `raise-reach`), not from a run.
- **Only programs show** whether `reify` gives Julia's value: any wrong field that no law reads back.

### What had to change in B1's and B4's code

1. **`no_method` called dispatch without its premises:** a type's handle below 2³², and a store that is small enough and well
   formed. `s_apply` checks them; B4's way back didn't. It now ends as unsupported there.
2. `catch_in` looks at the handler and closes it only when the exception has a value, and gives an enum of its own (`Caught`).
3. `throw` and `rethrow` are one call (`throws`, `throw_call`), so that both evaluators' specs have one more branch.
4. `uncaught` is cut into a function for each exception's fields, and the three roots end through one `ended`.
5. `leave` and `pop_exception` cut the list at once, without a loop. `own` reads one value, not a list of one.

B1's and B4's own `plants.py` look for the old text, so they don't run on this branch.

### The IR's checker (step 7)

**Proved, in about 70 lines.** `enter` has two ways on, as a branch has, and `Dominance.antt` took it as it takes
`gotoifnot`: 34 lines, no new idea. `leave` and `pop_exception` must name an `enter` that dominates them. Left:

- **It doesn't say that the handler is still open.** `leave` closes as many as it names, not those that it names. Code that leaves
  twice passes the check. Lowering has to promise it, or the checker needs a count of open handlers for each statement.
- **`Blocks.antt` doesn't know `enter`:** it doesn't end a block there, nor start one at the catch block.
- `Linear.antt` has no such statements; that belongs to the lowering of `try`.

## The layers for M10

| | Layer | Files | Lines | Waits for |
|---|---|---|---|---|
| 1 | Exception types in the store | `types` | 164, measured (30 of them proof) | nothing |
| 2 | `raised` | `base`; its printing in `cli` | 22 measured, and `cli`'s spec | nothing |
| 3 | The four statements and the checker | `ir` | 163, measured | nothing; then open handlers and `Blocks` |
| 4 | Handlers, exceptions as values, the way back | `eval` | 1,800, measured | 1 to 3 |
| 5 | Lowered code under the new evaluators | `lower`, `cli` | 150–300, estimated | with 4, or `main` doesn't build |
| 6 | A `MethodError`'s callee as a value | `base`, `eval`, `cli` | 100–200, B4's estimate | nothing; it makes `callee_value` go away |
| 7 | `throw` and `rethrow` in the builtins' table, constructors | `eval` | 100–200, B4's estimate | 4 |
| 8 | Lowering `try` | `lower` | not looked at | 4, 5 |

**Layer 4 is too large for one pull request.** It splits: first `reify`, `reported` and the throws, with a `catch_in`
that nothing opens a handler for; then handlers with `Machine`, `Agree`, `Trace` and `Laws`.

**Layer 5, from one trial:** eight places fail, at least, since a failure can hide those that use it. Seven are in `Refine.antt`, where
a step throws or a call isn't a builtin's: they need that no handler is open in lowered code, which `catch-none` turns
into today's rule, and that no lowered callee is `throw`. The eighth is `end_run`: its spec, `ended_of`, needs `reported`,
and `Pause.antt` then needs that `reported` doesn't read the trace.

## Corrections to the handoff

1. **The size.** 400 lines for the evaluators' layer is 1,800, and `Trace.antt` is only 101 of them.
2. **`Walk.antt` was counted by nobody.** It is exported to `lower` and says where a throw goes.
3. **The IR's checker isn't a risk.** B1 pointed at 60 mentions in `Dominance.antt`; it took 34 lines.
4. **B4's 100–200 lines of proof for the exception types** were 30: the default tactic did the rest.
5. **Answers 1, 3, 4 and 5 stay as they are.** Exact agreement needs no weakening for handlers. Answer 3 gets a reason: the
   agreement proof itself uses that running out of fuel can't be caught.
6. **"Handlers change `lower` hardly"** (B4, "Does lowering's theorem notice?") holds for the statement, not for the proofs.
7. **For A3:** `Process.excs` is a root, and a handler holds a statement and a world, so no handle.

## What isn't proved or checked

- `lower` and `cli`, as above. The binary that was compared is unproved.
- That `reify` gives Julia's values; B4 compared those with rc1.
- "No limit is caught" is proved for each throw (`limit-ends`), for a call with no room (`overflow-ends`) and at each level of
  the recursion (`limit-ends-rec`), not as one sentence about a whole program.
- That more fuel changes nothing (`mono` in the model): not tried with handlers and calls.
- The order of the `enter`s that a `leave` names, and `enter` with a scope.
- The collector: `new_cell` and the head of `move_one` weren't touched. A2's branch changes the same files.

## How to run it

```sh
bazel build //crates/verne/eval //crates/verne/ir                     # the proofs
bazel build //docs/frontier/reviews/02/b1/driver:handlers_unproved
bazel-bin/docs/frontier/reviews/02/b1/driver/handlers_unproved        # 62 cases
python3 docs/frontier/reviews/02/b2/plants.py                         # 21 planted bugs, about ten minutes
```
