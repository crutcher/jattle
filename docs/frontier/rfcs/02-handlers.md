# RFC 02, handlers: `try`, `catch` and `finally` on both evaluators

Research for #1637, part of RFC 02 (#921), toward M10 (#29). 2026-12-25, on `main` at `59866b01`. The
proved model is in [../reviews/02-handlers](../reviews/02-handlers/README.md). Nothing in `crates/` changes.

**Recommendation.** An activation's open handlers are a list in its `Frame`, and one shared function,
`catch_in`, decides what an activation does with a throw. The recursion asks it once in each level that a
throw passes through; the machine asks it in a loop that pops callers. It is the only place that tests
whether an exception may be caught, so a limit gets past every handler on both. In the model, `sim` survives
with one real change. But `sim` can't see a bug in what the two share, so two more laws are needed.

## Shapes

```
Handler   = { target, world }                     the catch block, and the world at its `enter`
Frame     gains handlers : List Handler           innermost first
Process   gains excs : List Catchable             the exceptions being handled, top first
Catchable = (e : Exception) × (catchable e ≡ true)
catch_in  : Exception → Machine → Option (ℕ × Machine)      none: the throw leaves this activation
```

`catch_in y m`, if `y` is catchable and a handler is open, closes the innermost one, puts `y` on `excs`, goes
back to the handler's world, and gives the catch block's statement.

## A rule for each question

**1. Where a handler lives.** In `Frame`: both evaluators already keep a waiting caller's frame, the recursion
in its own `Machine` and the machine in `Suspended`. `enter`, `:leave`, `:pop_exception` and `:the_exception`
are then ordinary cases of `s_step`. Only the unwinding differs:
- the recursion: `run_from_with`, on `stop y`, goes on at `catch_in`'s statement, or returns `thrown y`. Its
  caller gets that as its own `stop y`, as today;
- the machine: `raised` tries the running activation, then `unwind` pops callers until one catches.

The exception stack is in `Process`, because what a callee threw is read in its caller, and because `rethrow()`
and `current_exceptions()` are calls: as builtins they already act on the process. A catching activation goes
on with its own fuel left, as after a return, and pops cost none.

**2. The agreement theorem.** `lifted` (a move seen above other callers) must unwind them on `thrown y`, where
today it stops. For that, every exception has to go through `raised`, `unsupported` included. The new lemma is
`raise-reach`; the rest of `sim` keeps its shape. On fuel: a run that ends within its fuel ends the same with
more (`mono`), so the two may spend differently and still agree whenever both end (`any-fuel`). That is true
only because running out can't be caught.

**3. What is never caught:** `exhausted`, `unsupported` and the depth limit, by `catchable`, asked in `catch_in`
alone. `Catchable` keeps a limit off the exception stack by its type. `exhausted` can stay as the recursion's
way to pass "out of fuel" up (#1169): no handler sees it, and `out_of_calls` maps it at the root as now. A limit
also runs no `finally`, so the output stays a prefix of Julia's.

**4. 1.14's IR** (from rc1, in the README there):
- `enter l` has a value, the exception stack's depth, and `:pop_exception(%i)` cuts the stack back to it.
- `:leave(%i, %j)` closes as many handlers as it names. It keeps the world; a catch restores it.
- `finally` needs nothing of the evaluators. It is a catch block that ends in `Base.rethrow()`, and a second
  copy of the code for the normal way out, where a slot says which exit was taken.
- `rethrow()` takes the exception off the stack and throws it, and the catch puts it back. Otherwise an uncaught
  one would be reported as "caused by" itself.
- `enter` with a scope (`@with`) stays `unsupported` until `ScopedValue`s; it will be one more field of `Handler`.

**5. `Unwinds`: yes, and before M10,** in a stronger shape than RFC 02's item 6. `Refine.antt`'s `Sim` says of a
throw only that the process agrees. A catch block also reads slots and earlier values, so it should say:
> some steps reach a statement that throws `y`, in a machine that has `Agree` with `reval`'s state, `Keeps` the
> earlier values, and has the handlers it began with.

One lemma then turns it into "the run ends with `y`" (no handler) or "the run is at the catch block" (one).

## What the model proves, and what it refuses

| Planted bug | Agreement (`sim`) | Other laws |
|---|---|---|
| running out of fuel is caught | refused | refused |
| **the depth limit is caught** | **accepted** | refused: `catch-limit` |
| a limit is put on the exception stack | refused: its type | refused |
| **a handler stays open and runs twice (in `catch_in`)** | **accepted** | refused: `catch-closes` |
| the machine keeps the caller it caught in, so its handler runs again | refused | refused |
| the recursion skips its handler | refused | refused |
| `rethrow` leaves the exception on the stack | accepted | refused by a program, `rethrown` |
| a catch keeps the newer world | accepted | refused: `catch-closes` |

So M10 needs three kinds of proof: `sim`, laws of `catch_in`, and programs checked against Julia.

## Options rejected

- **Handlers in the machine's `State` only** (RFC 02's item 4 as written): the recursion would need its own.
- **One handler stack for the run, with caller depths:** popping a caller must also cut it, and `move-above`
  would have to renumber it.
- **Look up the handler before unwinding, by a scan:** faster for deep throws, but a second definition to prove
  equal. It can come later as an implementation of `unwind`.
- **A third case, `limit`, in the step's result:** the cleanest type, but `Step` is shared by `eval`, `reval` and
  lowering (RFC 01, item 3). It would move the test, not remove it.
- **Handlers on the machine alone:** a program would get different answers from the two roots.

## Layers for M10

Sizes are my estimates of changed lines, from the model and today's files; none is measured.

| Layer | Files | Check | Size |
|---|---|---|---|
| 1. `Unwinds`, no change in behaviour | `lower/proofs/Refine.antt` (24 places) | `lower` builds | 200–400 |
| 2. `catchable`, `Catchable`, SPEC's sentence | `base/specs`, `base/src/values.rt`, `docs/SPEC.md` | `base` builds | 60 |
| 3. `Handler`, the two new fields, `catch_in` and its laws; no statement opens a handler yet | `eval/specs`, `eval/src`, frame literals in `eval` and `lower` | `eval`, `lower`, `cli` build; same conformance output | 200 |
| 4. Both drivers catch; `sim`, `move-above`, `weight` | `eval/src/eval_ir.rt`, `eval/lemmas/Machine.antt`, `Agree.antt` | `eval` builds; the plants above | 400 |
| 5. The four statements, and `rethrow` | `ir`, `eval/specs/EvalIr.antt`, `eval/src` | hand-written `CodeInfo`s on both roots, against rc1 | 300 |
| 6. Lowering `try`/`catch`/`else` | `lower/specs` (`Desugar`, `Scopes`, `Lower`, `Reval`), `lower/src`, `Refine.antt` | `lower` builds; `ir_parity`, difftest | 1,000 |
| 7. `finally`, with `break`, `continue` and `return` through it | the same | the same | 600 |
| 8. `throw(x)` of any value, and "caused by" | `base`, `eval`, `cli` | conformance programs | 300 |

Layers 1 and 2 can start now. Layers 3 to 5 should wait for `crutcher/a469d9/stream-1`, which claims the same crates.

## Decisions needed

1. **Can a program catch the depth limit? (crutcher)** Suggested: **no**, as #1255 and RFC 01 say. rc1 ran 400,000
   nested calls, and the `cli` profile's `call_depth` is 200,000, so a catch there would print what Julia never does. Nor does Julia
   always catch its own: it drops a `try` around a call that it infers can't throw. The cost: a program that
   recovers from endless recursion works in Julia and stops in Verne. It is one line of `catchable`, and `sim`
   holds either way.
2. **Does the exception stack go in `Process`? (crutcher)** Suggested: **yes**, until there are tasks; then it moves
   to the task with the callers. I assume that #1638's nested runs pass the same process on.
3. **Does `Unwinds` land before M10, in the stronger shape? (crutcher; napes's side can build it)** Suggested:
   **yes**, as layer 1.
4. **Does `exhausted` stay an `Exception` for now? (crutcher, #1169)** Suggested: **yes**, never catchable.
