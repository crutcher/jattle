# B4: what is `e` in `catch e`?

Spike for RFC 02 (#921, #1637), 2026-12-25, on `spike/rfc02-b1`. The question comes from
[B1](../b1/README.md): Verne's `Exception` isn't a `Value`, so a catch block has nothing to put in a variable.

**Not for building on:** nothing here is proved.

## The forecast

Written before any code and before asking Julia. It isn't changed afterwards; the results stand beside it.

**The two shapes**

- **Late:** `Process` holds `Exception`s, and `the_exception` makes a value each time it runs.
- **Once:** `catch_in` makes the value, and `Process` holds values.

Both need the same two things beside them: a variant `Raised(Value)` in `Exception`, for what a program throws
itself, and a function back from a value, to print an uncaught `throw(e)` as today.

**What we expect**

1. *Once* works, and `Process` holds **values only**. The `Exception` beside it isn't needed: `throw(e)` has only the
   value, so the way back from a value must exist anyway, and `rethrow()` can use it too.
2. The way back runs in one place, where an exception leaves the program, and not at `throw`. Otherwise a program's
   own `throw(StackOverflowError())` becomes the limit, which can't be caught.
3. *Late* fails less often than the handoff says. A program's own mutable struct lives in the heap, and `Raised`
   holds a reference to it, so two late reads give the same object. For Julia's own exceptions, two late reads give
   equal immutable values, which `===` can't tell apart. **This rests on those types being immutable in rc1.** If one
   is mutable, only *once* is right for it.
4. Where *late* does differ: anything the value takes from the process and not from the exception, such as the world
   of a `MethodError`, or its function, which `Exception` has only by name.
5. Some fields have no faithful value yet: a message is a `String`, a world a `UInt64`, a scope a `Module`. Verne has
   none of them.

**The cases** (each on the recursion, the machine and the paused machine, with every small amount of fuel)

| | Case | Expected |
|---|---|---|
| 1 | `typeof(e)` and `e isa DivideError`, `e isa ErrorException`, `e isa Exception` | as rc1 |
| 2 | a field: `e.msg`, `e.var`, a `MethodError`'s `f` and `args` | as rc1, a symbol for the string |
| 3 | `e === e` over two reads of `the_exception`, for a built-in one and for a mutable struct | `true` |
| 4 | a mutable struct thrown, changed in the catch block, rethrown, read in an outer one | the change is seen |
| 5 | `throw(42)`, caught and uncaught | `42` |
| 6 | `rethrow()`, `rethrow(e)`, `throw(e)`: what is thrown, and how many exceptions are being handled then | 0, 0 and 1 left below it |
| 7 | `throw(StackOverflowError())` is caught, the depth limit isn't | as said |
| 8 | an exception caught in a callee, returned, and thrown by its caller | the same value |
| 9 | what an uncaught one prints after each of these | as today's text |
| 10 | B1's 19 cases | unchanged |

**Lines**

| Where | Changed lines |
|---|---|
| `base/src/values.rt`: `Raised` | 15–25 |
| `types`: six types and their fields, the generator with them | 30–60 by hand |
| `eval/src/eval_ir.rt`: the value, the way back, `throw`, `rethrow(e)` | 120–180 |
| `eval/src/process.rt` | under 5 |
| `cli/src/lib.rt`: printing `Raised` | 5–15 |
| The driver | 200–300 |

**Planted bugs** that the cases must see: a new object at each read; a stored field lost at `rethrow`; a limit that
gets a value; the way back at `throw`; `rethrow(e)` that leaves the old exception below; the world taken after the
handler's is back.

**A check with real programs:** every uncaught exception in `tests/conformance` sent through the value and back,
printing the same.

**Which result chooses which shape**

| Result | Choice |
|---|---|
| All cases right with values only | *once*, values only |
| The way back loses something that `rethrow()` must print, and can't be computed again | *once*, with the `Exception` beside the value |
| Making a value at the catch can fail, or changes the heap or the store in a way that the two evaluators don't share | *late*, or a value made at the throw |
| All built-in types are immutable, and *late* passes every case too | the choice rests on what the collector and the proofs of B2 have to follow |

## Results

*Not yet.*
