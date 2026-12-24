# The machine: a call waits as data

How Verne runs a call: the caller becomes a value in a list, and the run is one loop over that list.
The definitions are in `crates/verne/eval/specs/EvalIr.antt`, under "The machine". The research behind
them is RFC 02 (#921).

## Why

The plain way to run a call is by recursion: the step that meets the call runs the callee's whole body
inside itself, on the host's stack. Three things follow.

- **The budget can't be shared.** The callee starts with the fuel its caller has left, but nothing comes
  back, so a loop of calls spends the same fuel again in each (#664).
- **Depth costs native stack,** about 3 KB a call, on a thread that has to reserve 1 GiB.
- **Nobody can look at the callers.** A collector needs their frames as roots (M8), and `try` needs
  their handlers (M10). In the host's stack, neither the spec nor the code can read them.

## The shapes

```
Machine   = { frame, process, world }            the running activation; as before
State     = { code, pc, m : Machine, callers }   it, its place in its code, and who waits for it
Suspended = { code, pc, frame, world, dest }     a caller: where it goes on, and with what
Dest      = to_ssa i | to_place target           where the callee's value goes in it
```

`callers` is a list with the innermost caller last, as the code's `Vec` holds it. `code` is a number: 0
is the run's own code, and `b + 1` is the program's method body `b`. The process isn't in a `Suspended`,
because there is one process: a caller goes on with whatever its callee left in it.

## A move

`move` takes a `State` to the next one, or to how the run ends. It runs one statement, with `s_step`,
which sees only the running activation and answers with what to do next:

| The statement | The move |
|---|---|
| goes on, or jumps | the same callers, a new `pc` |
| calls a method | push: the caller is suspended at the statement after, and the body starts in a new frame |
| calls with no room left | the run ends with `StackOverflowError` |
| returns, and a caller waits | pop: the caller's frame and world again, the value put at its `Dest` |
| returns, and none waits | the run ends with the value |
| throws | the run ends with the exception (M10 will look for a handler among the callers first) |

A pop can throw: `x = f()` stores into the global `x` after `f` returns, and the store may be refused.

`s_run` moves until the run ends or its fuel does. **Every move costs one unit, whichever activation
makes it**, so one budget covers the whole run. A return is the callee's last move, not one more.

## What stays

With no method bodies, nothing is ever pushed, and the machine is the evaluator it was. That is proved
(`crates/verne/eval/lemmas/Machine.antt`), and it is why lowering's proofs hardly change:

- `s_step-none`: a step of the machine is `step`.
- `s_run-flat`: a run of the machine is `run_from`, whatever the room.
- `s_eval_ir-flat`: so `s_eval_ir` is `eval_ir`. Lowering's theorem, `lower-refines`, is stated over
  `s_eval_ir`.

One more lemma is for later proofs about calls. `move-above`: a move with other callers `k` below its own
is the same move, with `length k` more room. So what a body does can be proved once, on an empty list,
and used under any callers.

## Stopping and going on

A `State` is a value, so a run can stop after any number of moves and go on later: `s_run-split`. Lowering
carries that up to a whole program (`crates/verne/lower/specs/Run.antt`, "A program part-way"):

- `Running` is a paused program. `whole_of` is what it has left to do, done: how it ends, its process, and
  which top-level statement stopped it.
- `advance` takes it a little further. Its contract is that `whole_of` is the same before and after, and
  that the program is over or nearer its end, so a pause can't become a halt.
- `take_trace` takes out what the run did so far. Its contract is that `whole_of` is the same, with those
  events in front. It holds because no move looks at the trace (`crates/verne/eval/lemmas/Trace.antt`),
  so whoever runs the program can write what it did, keep nothing, and go on.

`verne` does that (`cli::session::step`): a program's output appears as it runs, and one that never ends runs
until it is stopped, as in Julia, in the memory it needs and no more.

## Choices, and what would change them

| Choice | Now | It changes if |
|---|---|---|
| Room | 100,000 callers, as before; about 0.8 KB each | Verne's depth limit is decided to be memory, or not to be Julia's `StackOverflowError` at all (RFC 01) |
| The limit's form | a call compares how many wait with the room | never: `move-above` rests on it |
| Fuel | one unit a move; `verne` gives a statement 2^62, which no run spends | a faster engine wants to charge only jumps back and calls (RFC 10) |
| Frames | copied into `Suspended` whole | M8 needs them in one place; `State` already is one |

## What it is for next

- **M8, the collector:** the roots are a function of the `State`: the running frame, each caller's
  frame, and the globals.
- **M10, `try` and `catch`:** a handler is one more field of an activation, and a throw pops callers until
  one has a handler.
