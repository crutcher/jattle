# A2: where does a collection go, and what does it cost?

Spike for RFC 02 (#921), 2026-12-25, on `spike/rfc02-a2`, from `spike/rfc02-b4`, so with streaming and with handlers.
A rough collector over Verne's heap, run inside calls on the machine (`--machine`).

**Not for building on:** nothing here is proved.

## The forecast

Written before any code. It isn't changed afterwards; the results stand beside it.

**From the brief,** with `--machine`, against the same unproved binary with the trigger on "never":

| What | Forecast |
|---|---|
| 1,000 calls that each make 1,000 objects and drop them: peak memory | under 5 MB, from about 200 MB |
| the same: time | 0.95–1.05 |
| `fib(27)` and a plain loop, which make no objects: time | at most 1.02 |
| 90,000 callers waiting, and the innermost makes a million objects | bad if the trigger ignores the callers: each collection walks them all. Then count the frames in the trigger, and measure again |
| a list of 100,000 live objects, growing | at most 1.3 |
| `tests/conformance/run`, collecting before every move | the same output from every program |

The code: 250–350 lines.

**New here,** since the brief was written before handlers:

| What | Forecast |
|---|---|
| Roots | the globals, the running frame, each waiting caller's frame, and `Process.excs`. Nothing else holds a value at the head of `move_one` |
| `excs` left out of the roots | the program whose only handle is in an exception being handled fails, and so does the one with a mutable exception that a callee threw. No program without a `try` notices |
| The callers' frames left out | the programs whose only handle is in a caller's slot or in a caller's statement value fail. Those with it in a global or in the running frame don't |
| Memory with streaming on | as small as without it, since both loops go through `move_one`. What is left is the program's code and a few hundred kilobytes of store |
| 90,000 callers, the trigger on the store alone | the first collections come at 1,000 cells or so, nearly all of them dead. So the store stays small and the trigger fires about every 1,000 objects: about 1,000 collections, each past 90,000 frames |
| The same, with the frames counted too | under 20 collections |

**No timings are taken now,** because the machine is busy. Peak memory, the output, and the number of collections, of
cells moved and of frames walked don't depend on that.
