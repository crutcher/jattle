# Roots, waiting and nested runs, with two evaluators

Research for #1638, part of RFC 02 (#921) and RFC 03 (#945), toward M8 (#27). 2026-12-25, `main` at
`59866b01`. The proved model is in [reviews/02-roots](../reviews/02-roots/README.md). Nothing in
`crates/` changes here. Words: the *recursion* is `eval_ir`, the *machine* is `s_eval_ir`.

**In short.** The machine alone collects inside a call. Both collect between top-level statements. The
agreement theorem stays as it is. A builtin that has to run Julia never waits in Rattle: it is prelude
Julia, or it ends by entering a body, so whatever waits is a frame, on both evaluators.

## The rule: what may be the machine's alone

> The machine may have alone what doesn't change what a run **means**: how it ends, the process it
> leaves, and its effects in order. **The test:** take the feature out, and what is left is `s_run`.

| Kind | Examples | On the recursion | What is proved |
|---|---|---|---|
| **1. Not in the meaning** | collecting inside a call; stopping after `n` moves and going on; memory per caller | absent | `s_run` with the feature is `s_run`. `Agree.antt` isn't touched |
| **2. When, not what** | writing output as it happens; waiting for input | the same meaning, delivered later or given at the start | the same, and the effects in order are equal |
| **3. In the meaning** | `try`; what a read returns; `stacktrace()`; tasks | present too, through the shared `s_step` | `Agree.antt` covers it |

- **Kind 3 has one way out, for what the recursion can't do at all.** It ends as `unsupported`, and the
  theorem becomes "the recursion agrees, or it ends as unsupported". Only tasks need this: a task that
  waits while another runs is a second stack. It is safe only if `unsupported` can't be caught, which I
  assume #1637 settles.
- **`stacktrace()` is kind 3, but cheap on both.** The recursion can pass its callers' code and statement
  numbers down. They hold no values.
- Fuel is outside the meaning, by the decision of 2026-12-25. So is memory: `docs/SPEC.md` lets a run
  abort when there is none left.

## 1. Roots

**The starting guess holds, and it is proved in the model.** A collection between any two moves leaves
the machine's run the same, move for move (`gc-same`). So the two evaluators agree whatever the machine
collects (`agree-gc`), and the agreement's proof has no word about roots.

| Option | Proofs | Memory |
|---|---|---|
| **a. Inside calls on the machine; between statements on both** | one lemma about `s_step`, used by both; the machine's callers held; nothing about the recursion's callers | the recursion keeps all garbage until the statement ends |
| b. A chain of the callers' frames passed down the recursion | the same lemma. Also every contract of the recursion must say that the whole chain is still held afterwards, since a callee may collect | as the machine's |
| c. Between statements only, on both | the least | both keep it all |

**What a real program would feel** (measured, today's `main`, both evaluators alike): a function that
makes a million mutable objects and drops each ends at 198 MB. The same loop with one object ends at
1.5 MB. That is about 200 bytes an object, and 40 MB for each second of CPU. A Julia program mostly runs
inside one call of `main()`, so (c) hardly collects at all, and nor does (a) on the recursion.

**Recommended: (a), and the machine becomes `verne`'s default when it collects inside calls.** The
recursion stays as the simple reference that `--recursion` runs. (b) buys memory for the evaluator we
would no longer run by default.

**One change to RFC 03's plan.** It states validity as "everything reachable from the roots is present".
Keep instead two local facts: *the handles in this frame and in the globals are present*, and *what a
present cell holds is present*. They imply RFC 03's (`reach-held`), and they are why (a) is cheap:

- A caller's frame stays valid through a callee with no argument, because the fact about it doesn't
  mention the heap, and outside a collection nothing stops being present (`back-ok`).
- `collect` must then promise one more thing: what a present cell holds is present. A collector that
  sweeps exactly what it didn't mark does so (`exact-collects`).

## 2. Safe points

**A safe point belongs to a driver, never to the shared step.** There are two:

1. **The head of `s_run`'s loop** (`eval_ir.rt`), on the machine. Roots: the globals, the running frame,
   each `Suspended`'s frame. Test there whether the store has doubled since the last collection, so that
   a deep stack isn't walked too often.
2. **Between top-level statements** (`run_stmts` and `run_top` in `lower/src/run.rt`), on both. Roots: the
   globals and `last`, the previous statement's value.

Values with no home there, read from the code:

| Value | Where it lives | At a safe point |
|---|---|---|
| a call's arguments, a returned value | locals of one move | gone: a move ends by putting them in a frame |
| `Dest`, `code`, `pc`, `world` | `Suspended` | hold no value |
| `last` | a local of the statement loop | live only at safe point 2; dead while a statement runs |
| a thrown exception's values (`MethodError`'s arguments) | the run's end, then an `uncaught` event | the run has stopped. A REPL that goes on needs the event to hold bytes (RFC 02, item 8) |
| an exception being handled | #1637's to place | *assumed:* in `State`, so a root |
| literals in the bodies | the program's code | hold no handle today. Macros (M12) can put any value in code, and then bodies are roots |

Nothing collects inside a builtin, so one large builtin call can't free what it drops.

## 3. Runs that nest

**One `State`, and no nested runs.** `eval` of an expression lowers it, adds its code to the program's
bodies, and *enters* it as a call does. The step already answers "enter this body" (`Called`'s `enter`),
and both evaluators already obey it. So the caller waits as every caller does, its frame is a root, and
`sim` needs no new case (only bodies that may grow, below). The alternative, a second run started inside a builtin, waits on the
host's stack on both evaluators, and its roots are out of reach.

- **`include`** is prelude Julia, as in Julia's own `include_string`: a loop that calls `Core.eval` on each
  statement.
- **Macros** are the same shape: a prelude loop in which a leaf builtin lowers up to the next macro call and
  returns it, and Julia calls the macro. The half-expanded code then waits in a slot.
- **It needs three things in the evaluators, for M11 and M12, not for M8:** `enter` must carry a world,
  since `eval` runs in the newest one and today a callee gets its caller's; the bodies must be able to grow
  during a run, where today they are a fixed argument of `move`; and lowering must reach the step as a
  parameter, since `lower` depends on `eval`.

## 4. Builtins that call Julia back

**No continuation kinds.** Each would be a new thing that waits, with its own roots, its own case in
`sim`, and its own unwinding for #1637. Two forms cover the list:

| Form | For |
|---|---|
| **Prelude Julia over leaf builtins** | a user's `show`, `==` or `iterate`; `_apply_iterate` over something that isn't a tuple (a loop collects it into one first) |
| **A builtin whose last act is to enter a body** | `invokelatest` (in the newest world), `_apply_iterate` over a tuple, `Core.kwcall` |

Until a function is moved to the prelude, its builtin says `unsupported` when it meets a type with a method
of the user's.

## 5. Reads

**What a read returns is in the meaning, so both have it. Waiting is the machine's alone.**

- **The spec:** the process gains `input`, the replies not yet read, end of file being one. A read takes
  the first. With none left, the run ends as `needs_input`, which can't be caught, and the read changes
  nothing.
- **The machine** still has its `State` then. The host delivers the output so far, waits, adds the reply, and
  goes on from the same statement. That is RFC 02's `Blocked` and `resume`.
- **The recursion** has lost its callers. It takes its input at the start, as from a file or a test, or runs
  the statement again with more. The theorem is the usual one: with the same input, the same end.
- **One new law, for the machine alone:** a run that blocks on `a` and goes on with `b` is the run on
  `a ++ b`. It is not proved here.
- **It fits the observer** (#921, 2026-12-25): the environment that chooses where events go also gives the
  replies. *To check against `crutcher/a469d9/stream-1` when it lands;* that branch wasn't pushed yet.

## Layers for M8 that touch the evaluators

In order. The store and its collector (#945, items 2 and 3) are not listed. Sizes are forecasts.

| | What | Files | Check | Lines |
|---|---|---|---|---|
| 1 | The rule, and SPEC.md's heap claim as RFC 03 rewords it | `docs/design/machine.md`, `docs/SPEC.md` | static presubmit | 40 |
| 2 | `roots` of a `State`; "held" for a frame, the globals and the cells; `s_step` keeps it | `eval/specs/Roots.antt`, `eval/lemmas/Roots.antt` (new) | the lemma; a root left out is refused | 300–500 |
| 3 | "Held" as `requires` and `ensures` on `s_step` and both drivers, once the store is in `Process` | `eval/src/eval_ir.rt`, `reflect.rt`, `eval/proofs` | the build; `Agree.antt` unchanged | 200–300 |
| 4 | Collect between statements, on both | `lower/src/run.rt`, `lower/proofs` | the corpus on both evaluators, collecting after every statement | 100 |
| 5 | Collect at the head of `s_run` | `eval/src/eval_ir.rt`, `eval/proofs` | `s_run`'s contract unchanged; the corpus, collecting before every move; the loop above stays under a few MB | 150 |
| 6 | The machine as `verne`'s default | `cli` | the corpus on both; `docs/design/machine.md`'s timings again | 20 |

Layer 2 needs no store, so it can start now. Layers 2 and 3 meet the streaming branch and #1637 in
`eval_ir.rt`: whoever lands second rebases.

## Proved, and not

- **Proved, in the model:** the claims of section 1, and that a caller's frame left out of the roots loses a
  cell that the program reads.
- **Not proved:** the same for Verne's own `s_step` (layer 2); "agrees or is unsupported" (kind 3); the law
  for reads. **Forecast only:** the sizes, and that the test at the loop's head costs little time.

## To decide

| | Question | Who | Suggested |
|---|---|---|---|
| A | Is the rule above the one for both evaluators? | crutcher | yes |
| B | Does the machine alone collect inside calls, and become the default when it does (layers 5 and 6)? | crutcher | yes; `--recursion` stays |
| C | May the recursion say `unsupported` where it can't follow, with the theorem weakened to match? | crutcher | yes, for tasks only, and only after B |
| D | No continuation kinds: callbacks are prelude Julia, or enter a body last? | crutcher and napes | yes |
| E | Is input part of the process, with waiting the machine's alone? | crutcher and napes | yes, once streaming has landed |
