# Two calls in one frame: notes of the proof

## Forecast (written before the first line of AnTT, 2026-12-25)

| File | Holds | Lines |
|---|---|---|
| `Code` | the language, Julia's order, the check | 130 |
| `Machine` | the walk of one activation, frames, the stack, the budget | 130 |
| `Walk` | walking ahead and joining later is running in order, both ways | 300 |
| `Sound` | what the machine answers is Julia's answer; the engine equals Julia's order | 200 |
| `Complete` | if all finish without error, some budget is enough | 250 |
| `Demo` | the examples, by computation | 130 |
| `Fork` | the tie to `Order` | 200, or left out |

Likeliest failure: `Complete`. It needs an induction on three things at once (depth of calls, elements left in the frame, code left after a stop). Second: `Fork` goes over the limit of 300 lines and is left out.
I expect the general code motion to be affordable, because putting an operation off is always right, and only doing one early needs a condition.
I expect point 2 of `RULE.md` to be too weak: a store *before* the first call is harmful too, since the fallback would do it twice.
