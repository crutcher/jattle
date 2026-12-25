# B1: `try` and `catch` in Verne's two evaluators, unproved

Spike for RFC 02 (#921, #1637), 2026-12-25, on `b33144ae` (`crutcher/a469d9/stream-3`). The brief is spike B1 in
`docs/frontier/rfcs/02-spikes.md` on `claude/rfc02-planning-463743`. The design it tests is
`docs/frontier/rfcs/02-handlers.md` on `claude/rfc02-handlers-cbc824`.

**Verdict: keep the design.** Handlers in each `Frame`, the handled exceptions in `Process`, and one shared
`catch_in` work in the real evaluators. All 19 cases end right on both, with the same process. What the page lacks
is a value for `e` in `catch e`; that has to be settled before the proofs.

**Not for building on:** nothing here is proved, and the spec doesn't have the new statements. Only targets whose
names end in `_unproved` build.

## How to run it

```sh
bazel build //docs/frontier/reviews/02/b1/driver:handlers_unproved
bazel-bin/docs/frontier/reviews/02/b1/driver/handlers_unproved    # 19 cases
python3 docs/frontier/reviews/02/b1/plants.py                     # eight planted bugs, on a clean tree
```

The driver runs each case on the recursion, on the machine, and on the machine paused after every move
(`s_listen`), and compares the end, the output, the handled exceptions, the globals, and the sizes of the rest of the
process. Then it does the same with each amount of fuel from 0 to 79, so that a run stops at every early move.

*On `spike/rfc02-b4` the driver has 43 more cases, and `Process` holds values: see [B4](../b4/README.md), which answers
"What is `e`?" below.*

## Against the forecast

| What | Forecast | Result |
|---|---|---|
| Changed lines in `crates/` | 200–300 | 199 added in three source files, 21 removed |
| The driver | 250–400 lines | 469, and 55 for the stack's measurement |
| Cases right on both evaluators | all | all 19: eight from the model's Julia programs, eleven more |
| `tests/conformance`, on both | no change | 387 runs of the binary, 0 differ |
| The recursion's stack for each call | under 2.6 KB | 1,553 bytes, from 1,344 without the change |
| `fib(27)` | at most 1.03 | **not measured:** the machine was busy |

The stack is measured on an unproved build, with 8 MiB: 5,401 calls deep, from 6,238. So a call takes **209 bytes
more (16%)**. `limits` measured 2.3 KB on the shipped binary, which is compiled otherwise. Adding 209 bytes to that
gives about 2.5 KB, under the 4 KB that `limits` allows, but this sum isn't a measurement.

**Planted bugs:** all eight were seen.

| Bug | Cases that go wrong |
|---|---|
| The machine delivers a value before its caller runs again | `store` |
| The depth limit is caught | both depth cases |
| Running out of fuel is caught | 11 cases |
| A catch keeps the newer world | `world, caught` |
| A handler stays open when it catches | the driver never ends |
| `rethrow` leaves the exception on the stack | both `rethrow` cases |
| The recursion doesn't catch | 11 cases |
| A caller that catches keeps its callee's fuel | 5 cases |

## What differs from the handlers page

1. **A delivery that throws needs its caller restored first.** Today `move_one` puts back the caller's code and
   fuel only after `deliver` has succeeded. With handlers it must be before, or the catch block is looked up in the
   callee's code. The model has this right (`returned_to`); `main`'s code doesn't need it yet.
2. **All throws reach one function.** `move_one` had nine places that ended the run with `Thrown`; all now go through
   `raised`. Running out of fuel isn't a throw on the machine, and stays apart.
3. **`rethrow` is also called through a value.** rc1 lowers a user's `rethrow()` to `%6 = Main.rethrow; (%6)()`, and
   only `finally`'s to `Base.rethrow()`. So it has to be in the builtins' table. The spike has only the second form.
4. **The IR's checker has work that the page's layers don't list.** `enter` has two ways on, so the walk that decides
   dominance has a new edge, and `leave` and `pop_exception` must name an `enter` that dominates them.
   `Dominance.antt` mentions the functions concerned about 60 times.
5. **The depth that `enter` gives** is an ordinary `Int` in the statement values. A program can't read it, since
   lowering never names it elsewhere, but a law about `pop_exception` has to say that.

## What is `e`? (spike B4)

`the_exception` gives a stand-in here: the symbol of the exception's type name. What was learnt:

- **An `Exception` can't be put in a slot,** and Verne's type store has no `DivideError` or any other exception
  type. So `typeof(e)`, `e isa DomainError`, `e.msg` and `println(e)` all need the types first.
- **The way back is needed as well.** `rethrow()` throws the `Exception` it took off the stack, and needs no value.
  `throw(e)` and `rethrow(e)` start from a value, and an uncaught one must print as it does today.
- **Two shapes.** Either `Process` holds `Exception`s and a function makes a value when `the_exception` runs (RFC 01's
  `reify`), or a catch makes the value once and `Process` holds values. In Julia `e === e` for two reads, and a
  mutable exception keeps what a program stored in it. Only the second gives that for mutable ones.
- **Roots:** either way, an exception holds values (`MethodError`'s arguments), so the collector must follow it.
- **The names Verne adds** (`Exhausted`, `Unsupported`) never become values, since `catch_in` stops them.

## For the proofs (spike B2)

**Contracts that change:** `entry`, `entry_frame`, `start`, `s_call`, `s_step`, `run_from`, `move_one`, and through
them every root. New ones: `catch_in`, `raised`, `rethrow` and the four statements.

- **`Machine.antt`:** `lifted` leaves a stopped run alone, and must unwind the callers above it on a throw.
  `returned_to-above`, `moved-above` and `move-above` follow it. `moved-weight` needs that popping callers lowers
  `weight`. `s_go-flat` needs that with no callers, `raised` is `catch_in`.
- **`Agree.antt`:** `not-ok` says that a callee's throw ends the caller's run too, which is no longer so. It becomes the
  model's `raise-reach`.
- **`Trace.antt`:** `Blind` for `catch_in`, `rethrow` and the four statements, then `returned_to-after` and
  `moved-after` through `raised`. The three literals of a process there gain a field, as do about 23 others in
  `eval` and `lower`.

## What clashes with A2 (the collector)

- Both change `process.rt`'s `Process` and its literals, and `empty_process`.
- A2 adds a line at the head of `move_one`, and B1 rewrites how it ends. The merge is small.
- A2's roots don't have the exceptions being handled. They must be added. Handlers hold no values.

## What isn't covered

- Timings, and anything on the shipped, proved build.
- Lowering `try`, "caused by" in the printed error, `current_exceptions()`, `enter` with a scope.
- The warning that rc1 prints when a catch block reads a global that its world doesn't have yet
  ([julia/world7.jl](julia/world7.jl)).
- Random programs. The fuel sweep is over 19 programs written by hand.

The Julia programs for the model's eight cases are on `claude/rfc02-handlers-cbc824`, in
`docs/frontier/reviews/02-handlers/julia`. [julia/](julia) has four more, run on rc1. In `store`, a constant refuses
the value and not a typed global, which Verne doesn't have. `world, caught` prints 7 and not `typeof(e)`.
