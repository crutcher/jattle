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

**Verdict: once, and values only.** `catch_in` makes the value, `Process` holds `excs : List Value`, and nothing
else of the exception. All 62 cases end right on both evaluators: B1's 19 and 43 new ones.

**What decided it isn't what the handoff expected.** In rc1 every exception type in Base is immutable
([types.out](julia/types.out)), and a program's own mutable one lives in the heap. So *late* also gives the same `e`
twice and keeps a stored field. With the throw's world kept beside each exception, *late* passes every case.
Three other things choose *once*:

1. **The way back from a value is needed anyway,** for `throw(e)` and `rethrow(e)`. With it, the `Exception` beside
   the value has no use.
2. **An `Exception` that is kept goes stale.** rc1 works out a `MethodError`'s candidates when it prints, so a method
   defined in the catch block is listed ([u_method_later.out](julia/u_method_later.out)). Verne's `Exception` has
   them from the throw. (Read, not run: no case of the driver defines a method in between and compares the text.)
3. **There is less to follow.** The collector and the proofs see a list of values, as in a frame's slots, and never
   look inside the 16 cases of `Exception`. *Late* also has to keep a world that has no other use.

### Against the forecast

| What | Forecast | Result |
|---|---|---|
| Cases right with values only | all | all 62, with each amount of fuel from 0 to 79 |
| `base/src/values.rt` | 15–25 lines | 13 |
| `types` by hand, with the generator | 30–60 | 47 |
| `eval/src/eval_ir.rt` | 120–180 | 171 |
| `eval/src/process.rt` | under 5 | 2 |
| `cli/src/lib.rt` | 5–15 | 2 |
| `lower/src/run.rt` | not foreseen | 5 |
| The driver | 200–300 | 464 |
| `tests/conformance` against B1's binary | the same | 422 runs, 0 differ; the evaluators agree on all 211 programs |
| Uncaught exceptions through the value and back | the same | 418 of 422 runs; the other four are below |

**Planted bugs:** all ten are seen, by at least one case each ([plants.py](plants.py)).

| Bug | Cases that go wrong |
|---|---|
| Each read makes a new object, so a stored field is lost at `rethrow()` | `two reads`; `changed, then thrown on` |
| A mutable exception is thrown by value | `changed, then thrown on` |
| The depth limit gets a value | both depth cases |
| The way back runs at `throw` | `throw(StackOverflowError()), caught`; `changed, then thrown on` |
| `rethrow(e)` leaves the old exception below | 11 |
| `throw(e)` takes the place of the old one | 10 |
| `rethrow(e)` throws the one being handled | `rethrow(another)` |
| The value has the handler's world | `e.world` |
| An uncaught value isn't turned back | B1's two `rethrow` cases, `uncaught: DivideError` |
| An uncaught mutable struct isn't read from the heap | `uncaught: M(2)` |

*Late* without the world is seen by `e.world` alone.

Of the 418, at least 112 end with an exception that did go through a value: 66 with a `MethodError`, 36 with an
`UndefVarError` and 10 with a `DivideError`. The other types have no value yet and were left alone.

**The four runs that differ** are two programs whose `MethodError` names a function that Verne has no value for:
`axes` (`run/index_end.jl`) and `isless` (`run/tuple_order.jl`). The first version of this check skipped them
without a word, and a third that was a gap in the spike and is fixed.

## What `Process` holds, for B2 and A3

```
Process.excs : List Value         -- the exceptions being handled, the newest last
Exception gains: raised Value     -- what a program threw, or threw again
```

- **`reify : Exception → ℕ → Process → Option Value`,** run by `catch_in` only, with the world of the throw. It changes
  neither heap nor store, so making the value can't make the evaluators differ. It gives none for a limit, for a
  type that the store doesn't have, and for a function that has no value.
- **None ends the run as `Unsupported`,** which nothing catches. So a program never sees a wrong `e`, and each new type
  only turns such an end into a catch.
- **`rethrow()`** pops a value and throws `raised v`. **`rethrow(e)`** pops one and throws `raised e`. **`throw(e)`** pops
  nothing. A catch of `raised v` pushes `v` itself: that is why identity holds.
- **`uncaught : Exception → Process → Exception`** is the way back. It runs once, after either evaluator, where the
  exception becomes the `uncaught` event. It isn't part of a run.

**Order in `catch_in`:** the value is made before the handler's world is back.

## The questions

**Can `thrown : Exception` become `thrown : Value`?** Not now, and it needn't. Keep the enum as the way Verne's own code
throws: `Builtins.antt` throws from pure functions that have no process; the limits need a case that is no value;
and the printing reads it. As `Process` no longer mentions it, changing it later touches neither handlers nor roots.

**What does the collector follow?** `excs`, each value as it follows a slot. Handlers hold no values. An exception on its
way, `raised v`, exists only inside one move, so a collection at the head of `move_one` never meets it. `uncaught`
reads the heap after the run, so a last collection must not come between the two.

**What stays out of a program's reach?** `Exhausted`, `Unsupported` and Verne's `StackOverflowError`, by two guards:
`catchable` refuses them, and `reify` has no value for them. A program's own `throw(StackOverflowError())` is
`raised`, and can be caught, as in rc1. That works only because the way back doesn't run at `throw`.

**Does lowering's theorem notice?** Read, not built. With the way back after the evaluators, the statement stays:

- `Refines … (rv.threw y)` in `lower/proofs/Refine.antt:5137` says that the run ends with `thrown y`, the same `y`. A way
  back inside the evaluators' roots, as this spike first had it, would break this.
- `s_threw : Exception → Stop` in `lower/specs/Reval.antt:51` and `OutRel (thrown x) (rv.threw y) = x ≡ y` in
  `lower/proofs/Front.antt:495` don't look inside the exception.
- `ended_of` in `lower/specs/Run.antt:114-118` gains `uncaught`. `lower/lemmas/Pause.antt:61` then needs that `uncaught`
  doesn't read the trace.
- When `reval` gets `try`, it needs `reify` too, and with it the world of the throw, which `RState` doesn't have.

## Layers for M10

Sizes are estimates, but for the code, which is this spike's.

| | Layer | Files | Lines |
|---|---|---|---|
| 1 | Exception types with their fields in the store | `tools/julia/builtin_types.jl`, `types/src/{builtins,lib}.rt`, `types/specs/Lib.antt` (`builtin`), `types/proofs/{Decls,Invariants}.antt` | 50 of code, 100–200 of proof |
| 2 | `raised` | `base/src/values.rt`, `base/specs/Lib.antt`, `cli/src/lib.rt`, `cli/specs/Lib.antt` | 40–60 |
| 3 | A `MethodError`'s callee as a value, not a name | `base`, `eval/src/{builtins,eval_ir}.rt`, `cli`, and their specs | 100–200 |
| 4 | `reify`, `uncaught` and their laws | `eval/src/eval_ir.rt` or a file of its own, `eval/specs/EvalIr.antt`, `lower/{src/run.rt,specs/Run.antt,lemmas/Pause.antt}` | 130 of code, 150–300 of spec and proof |
| 5 | `throw` and `rethrow` in the builtins' table; constructors such as `DivideError()` | `eval/src/builtins.rt`, `eval/specs/Builtins.antt` | 100–200 |

Layers 1 to 3 don't need handlers and can go first. Two laws are worth stating in layer 4: `reify` of a limit is none;
and `uncaught (raised v)` prints as the exception that `v` was made from.

**Which types first**

1. `Exception`, `DivideError`, `StackOverflowError`, `BoundsError`, `InexactError`: Verne has a value for every field.
   rc1 gives a single index bare and several as a tuple, and `InexactError`'s arguments start with the type
   ([fields.out](julia/fields.out)); `Exception` holds a list and a name.
2. `MethodError`: 35 of the 211 programs end with it, more than with any other. Its `world` needs `UInt64`.
3. `UndefVarError`: `var` is a symbol; `world` needs `UInt64`, and `scope` a `Module`.
4. `ErrorException`, `DomainError`, `ArgumentError`: their message needs `String` (M8).
5. `TypeError`, `FieldError`: they hold a type, where `Exception` has only its printed name, so as in layer 3 the
   throw has to keep the value.

Until then a field without a faithful value should end the run as unsupported. The spike uses stand-ins: a symbol for a
message and for `Main`, an `Int` for a world.

## Corrections to the handoff

1. **"Only the second shape does that"** (its row for B4) isn't so; see the verdict. *Once* is right for other reasons.
2. **B1's "`rethrow()` … needs no value":** it now throws the value again.
3. **RFC 01's `reify : Defs → Exception → Value`** can't be total, and needs more than `Defs`: the world of the throw and
   Main's bindings, as `Exception` names a function only by its name. Layer 3 removes the second need.
4. **RFC 01's "the only reader at `catch`":** there is a second one, `uncaught`, at the end of the run.
5. **For A3 and A2:** the exceptions being handled are values, not `Exception`s.
6. **For "caused by":** what is left in `excs` at the end is printed through the same way back, each value once.

## How to run it

```sh
JULIA=path/to/julia sh docs/frontier/reviews/02/b4/julia/run.sh   # rc1's own answers
bazel build //docs/frontier/reviews/02/b1/driver:handlers_unproved
bazel-bin/docs/frontier/reviews/02/b1/driver/handlers_unproved    # 62 cases
python3 docs/frontier/reviews/02/b4/plants.py                     # ten planted bugs, then both late shapes
python3 docs/frontier/reviews/02/b4/roundtrip.py                  # the conformance programs, three binaries
```

B4's cases are in [values.rt](../b1/driver/src/values.rt), beside B1's.

## What isn't checked

- **Proofs:** nothing here is proved, and no proved target was built. The sizes for proofs are estimates.
- **The world, if a callee can move on to a newer one.** Unwinding puts the callers' worlds back, so a value made at the
  catch would have too old a world. Verne's callees can't do that today (from reading). With `invokelatest` or
  `eval`, the throw has to keep its world.
- **Candidates defined after the throw.** rc1 marks them "method too new"; Verne has no such text.
- **A Base function's `MethodError`:** rc1's arguments differ for some (`div(1, nothing)` has a rounding mode as its third),
  as they do on `main` when printed.
- **`throw` or `rethrow` read as a value** (`Main.rethrow`), constructors, `showerror` methods of a program's own,
  `current_exceptions()`, "caused by", and lowering `try`.
- **Time and stack:** not measured.
