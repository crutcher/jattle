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

## Results

**Verdict: keep.** One safe point, the head of `move_one`, is enough for the machine. The roots listed are all of them, and
memory stays small with streaming on. **Change the trigger:** counting the store alone, or the callers too, isn't
enough. It has to count what the last collection looked at. The timings wait for a quiet machine.

### Against the forecast

| What | Forecast | Result |
|---|---|---|
| 1,000 calls that each make 1,000 objects: peak memory | under 5 MB, from about 200 | under 2 MB, from 197 |
| The same, with a line printed after each 100 objects | as small | under 2 MB, from 197 |
| 90,000 callers waiting, the trigger on the store alone | about 1,000 collections past 90,000 frames each | 978, which look at 1,850 million values |
| The same, with the callers counted | under 20 collections | 11, which look at 21 million |
| A list of 100,000 live objects | time only | 7 collections, 260,000 values looked at, the same memory |
| Conformance programs, collecting before every move | the same output | the same from all 211, in 437,388 collections |
| `excs` left out | both exception programs fail, no program without `try` | so |
| The callers' frames left out | the programs with the handle in a caller fail | so, after the slot's program was rewritten; below |
| Lines | 250–350 | 366 added in `crates/`, of which about 80 only choose the trigger and report counts |
| Specs changed | the brief stops at more than a few places | none |
| Every time | see the forecast | **not measured** |

Beside these, 68 cases of B1's driver (its 62 and 6 new) end alike on the recursion, which never collects, on the
machine, and on the machine paused after each move. Both machines collect before every move. With nothing collected, this branch and
B4's binary print the same on 422 runs, both evaluators.

"Before every move" has one exception: with more than 1,000 callers waiting it collects only when the store has doubled.
Otherwise a deep recursion never ends.

**The conformance programs prove little here.** 16 of the 211 make an object, and only 5 cells are freed in all. The
root programs and the driver carry this result.

### Memory and work

Peak memory in MB, then the number of collections and the values looked at. A program that makes no objects shows
1.9 MB when measured this way, so nothing below that can be seen.

| Program | `never` | `store` | `frames` | `work` |
|---|---|---|---|---|
| million | 197 | 1.9; 978; 59 thousand | 1.9; 975; 53 thousand | 1.9; 976; 59 thousand |
| prints | 197 | 1.9; 978; 52 thousand | 1.9; 975; 42 thousand | 1.9; 976; 52 thousand |
| grows: 100,000 live, a million dropped | 267 | 44; 67; 2.2 million | 44; 67; 2.3 million | 46; 63; 2.3 million |
| waiting: 90,000 callers | 319 | 122; 978; **1,848 million** | 143; 11; 21 million | 171; 5; 9 million |
| wide: 600 callers with 400 lines each | 236 | 40; 978; **954 million** | 40; 615; **600 million** | 65; 9; 9 million |
| large_cells: a tuple of 500 in each object | 323 | 20; 19; 58 thousand | 20; 19; 39 thousand | 21; 19; 58 thousand |

Few cells move: at most 1,956 when a million are dropped, and 96,000 in `grows`. The rest of the cost is marking.

## The questions

**Where does the collection go?** At the head of `move_one`, before the fuel is looked at. Both loops go through it. There,
no value is on its way: a call's arguments and a returned value live inside one move. Planted one line before a
returned value is delivered, the same collection breaks every root program. One move makes at most one cell, so
the store can't run past the trigger by more. That changes with the first builtin that makes many.

**Is a safe point between statements needed?** Not on the machine. The next statement's first move does it, and
`statements.jl` covers it. `last`, the previous statement's value, is no root there: a statement that runs replaces
it, and nothing reads it before. The recursion still needs that safe point, and there `last` is a root (from
reading; the recursion doesn't collect here).

**Does any value live outside the roots?** No cell was lost. The whole list, for A3:

- the globals, `Assigned` and `Constant`;
- `Process.excs`, every entry and not only the newest;
- the running frame's slots and statement values;
- every waiting caller's slots and statement values.

Three things for A3 to say:

1. **The end of the run.** An uncaught exception is in none of these, and `uncaught` reads the heap for it. A collection
   between the two loses it (planted, and seen). A REPL that collects between two inputs has to root what it still
   prints, `last` too.
2. **The slots need their own word.** Lowering makes only `Assign(t, Atom v)`, never an assignment from a call. So a caller's slot
   holds nothing that one of its statement values doesn't, and no Julia program can show that slots are roots. The IR
   allows more, so the driver has the case by hand.
3. **Every handle in a held frame has to be present,** not only those that will be read. The collector checks this as it
   marks, and it held in every run.

**What is left in memory?** The waiting callers: 90,000 take 120 MB, about 1.3 KB each. And objects that a program
no longer uses but a statement value still names, since those are cleared only when the statement runs again or
the frame ends. rc1 may free such an object earlier.

**What must the trigger count?** The values that the last collection looked at.

- The store alone: 90,000 callers are walked for each 1,000 objects.
- The callers too, as the brief has it: right for `waiting`, wrong for `wide`. 600 callers with long bodies hold as many
  values as 90,000 short ones, but count as 600.
- `work`: collect when the store has doubled, or has grown by an eighth of the values last looked at, whichever is more. Then each
  new object pays for at most about eight values, whatever the shape of the stack. New callers pay for themselves,
  since each took a call to make. The test in `move_one` is one comparison, with no look at the callers.

The price is memory: 50 MB of dropped objects beside a stack of 120 MB. The eighth is a guess until it is timed.

It counts cells, not bytes. With large tuples in each object, 1,024 cells were 19 MB. Arrays will need bytes.

## Planted bugs

[plants.py](plants.py). Beside each bug the collector passes over a handle whose cell is gone, so a program goes wrong
only by what it reads. Names in quotes are the driver's cases.

| Bug | What goes wrong |
|---|---|
| **The callers' frames left out** | `argument`, `cell`, `cycle`, `identity`, `nested`, `slot`, `statement`, "held by a waiting caller's slot only" |
| Only the callers' slots left out | "held by a waiting caller's slot only" |
| Only their statement values left out | `statement` |
| Only the caller on top is a root | `cell`, `cycle`, `nested`, `slot`, `statement` |
| **`excs` left out** | four of the new driver cases |
| Only the newest of `excs` | "held below another exception" |
| The globals left out | `global`, `statements` |
| The running frame left out | all nine root programs, eight driver cases |
| Tuples, instances or cells not followed | 4, 2 and 3 programs |
| The handles don't move with the cells | `argument`, `cell`, `identity`, `slot` |
| A handle given twice | five driver cases, by the count of cells made |
| A collection inside a return | all nine root programs, "held by a waiting caller's slot only" |
| A collection after the run, before the exception is printed | "uncaught from a callee, printed after the run" |

The first version missed one: with only the slots left out, nothing failed. That led to point 2 above.

**A handle given twice does no harm to a program.** By reading: if the roots are complete, a dropped cell's handle is nowhere
in the program. Only the driver sees it, since it compares how many cells were made. The rule "never reuse" is there for
the proof that the evaluators give *equal* values, not for safety.

## What the store needs from `Process`

In RFC 03's terms (its draft, `03-heap-and-state-interfaces.md`):

- **`Process.heap` becomes a `Store`** with `place`, `add` and `made`. Only six functions touch it: `new_cell`,
  `cell_field`, `setprop`, `materialize`, and `getprop` and `call_process`, which pass it on.
- **The spec's heap stays a list that only grows** (`objects`), and `present` is the sorted list of handles. This spike's model
  is only the cells that are left, which is wrong after a collection. The build accepted it since nothing is proved.
  The real one needs the ghost `history`.
- **`made`, not the length, is the next handle.** `new_cell`'s spec now says `length heap`: true of `history`.
- **`load` needs "its handle is present".** That is the local fact of the roots page: what a frame holds is present, and what
  a present cell holds is present.
- **The trigger's numbers live in the store,** so they survive from one statement to the next, and the model leaves them
  out, as it does dispatch's cache.
- **Handles are `u32` in `Value.Ref`.** They run out after 4.3 billion objects, live or not, and the run then ends as
  unsupported. RFC 03 has `u64`.

## What clashes with B2

A trial merge with `spike/rfc02-b2` at `be84f953`, where `eval` builds proved with handlers, has two conflicts, each of one line:
`Process.heap`'s type in `process.rt`, and `materialize`'s signature in `reflect.rt`, which B2 made `pub`. `eval_ir.rt` merges
by itself. The merged code wasn't built. The store and the collector are in a file of their own, `eval/src/store.rt`.

What the merge doesn't show:

- **B2's proved functions that touch cells** (`new_cell`, `cell_field`, `setprop`, `materialize`) read a `Vec<Cell>` by position.
  With the store, their proofs need `place` and "this handle is present".
- **`move_one`'s contract** is where the two meet. A collection in front makes a move "the same move from an equal state". If the
  model leaves collection out, B2's proof can stand and gets one lemma before it.
- **B2 has put `excs` and the handlers in the model,** which A3 needs to name the roots. This branch, from B4, has neither.

## Corrections to the handoff

1. **"Then count the frames in the trigger"** (the brief) isn't enough; see `wide`.
2. **A2's row, "is `move_one` the only safe point":** yes for the machine.
3. **"A function that makes a million mutable objects":** not in one call. Each activation has a million steps, about 77,000
   objects in such a loop. These programs use 1,000 calls.
4. **"The conformance programs print the same"** is a weak test of a collector; see above. A3 and M8 need programs that hold
   objects, and `roots/` can go into `tests/conformance/run` as it is.
5. **The roots page's table** should say that `last` is dead at the machine's safe point, but not once a REPL prints it, and that
   an uncaught exception's value is a root until `uncaught` has run.
6. **Working answer 5** holds: `excs` are roots, all of them.

## How to run it

```sh
python3 docs/frontier/reviews/02/a2/measure.py roots conformance before   # seconds
python3 docs/frontier/reviews/02/a2/measure.py memory                     # about a minute
bazel build //docs/frontier/reviews/02/b1/driver:handlers_unproved
bazel-bin/docs/frontier/reviews/02/b1/driver/handlers_unproved            # 68 cases
python3 docs/frontier/reviews/02/a2/plants.py                             # two minutes; needs a clean tree
```

One program: `VERNE_GC=work VERNE_GC_COUNTS=1 verne_unproved --machine FILE`. `VERNE_GC` is `never` (the default), `store`,
`frames`, `work` or `always`, and `VERNE_GC_LEAST` is the smallest store that is collected, 1,024 by default. A read of a missing
cell ends the run with "the collector lost cell".

**The timings, for a quiet machine.** One run takes them all, and refuses to start at a load of 4 or more:

```sh
python3 docs/frontier/reviews/02/a2/timings.py        # 7 rounds; `timings.py 3 fib loop` for less
```

It builds B4's binary and this one, and prints each program's time over `never`, beside the forecast. It was run once
on two programs, to see that it works, and those numbers were thrown away.

## What isn't checked

- **Every time:** what the test at each move costs `fib` and a loop, what the binary search costs against B4's `Vec`, and
  whether an eighth is right for `work`.
- **Proofs:** nothing is proved and no proved target was built.
- **The recursion** never collects, and nothing here collects between its statements.
- **`try` in real programs:** lowering has none, so the exceptions' cases are IR by hand.
- **One long pause:** a collection looks at everything at once, at most 1.9 million values in these programs.
