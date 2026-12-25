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
