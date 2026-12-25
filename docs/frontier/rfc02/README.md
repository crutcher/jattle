# `rfc02/next`: RFC 02's research branch

Everything else for RFC 02 is built on this branch. It is `main` at `89e65ee9` (2026-12-25) with four pieces of open work on top. It is ours to break,
so nothing here waits for review, and nothing here lands on `main` from this branch: each part goes there by its own pull request.

## What is in it

Each part is one merge, so `git log --first-parent` lists them, and `git revert -m 1 MERGE` takes one out (a later part may need a hand).

| Part | From | What it brings |
|---|---|---|
| Streaming | #1642, #1662, #1667, #1671 (`crutcher/a469d9/stream-4`) | Output comes out as the program runs; the fuel is 2^62 |
| Handlers, and the meaning | `spike/rfc02-trees`, which has `spike/rfc02-b2` | `try` on both evaluators, with exact agreement; the machine's runs as looks at one tree; more fuel changes nothing |
| Every exception can be caught | written here, one commit | Eight more exception types, and a proof that none is left out |
| Integer words | #1707 (`crutcher/a469d9/int-widths-1`) | Integer operations over any width |
| Speed | #1179 to #1182 (`speed-4-arguments`) | O3; `+` isn't searched for among the type names; `bench.ts` |

**Not in it:** the collector (`spike/rfc02-together`). Its store contradicts the contracts that handlers are proved with.

## What was decided in the merge

| Question | Decision |
|---|---|
| Messages | A caught exception's message is a `String`, now that there are strings |
| Stand-ins left | A symbol for `Main`, and for a type or function that Verne has no value for (`isless`); an `Int` for a world (`UInt64`) and for a code point (`UInt32`) |
| Which exceptions can be caught | All but the three limits (`catchable`). `reify` has a line for each, and `reify-caught` fails the build if a new one has none |
| Numbers of the builtin types | `main`'s stay, ours come after: `Exception` 40 to `StackOverflowError` 45, `StringIndexError` 46 to `CodePointError` 53. The tables are generated |
| A `MethodError` of a builtin type (#1649) | Caught as a `MethodError` whose `f` is the type, and reported as `main` does |
| `Process` | `main`'s `naming`, then `excs` |
| `Core.throw(x)` in a program | Still "not supported": the evaluators could run it, but lowering's proof has no throw yet (`core_callable`) |
| A statement's end | `ended_of` reports a program's own exception, as the evaluators' own roots do |
| Speed against throws | No conflict: only an error's report copies the arguments, and a handler sees that report |

## What is proved, and what isn't

`bazel build //crates/verne/...` passes: `eval`, `lower`, `cli` and the `verne` binary are proved with handlers, with no axiom and nothing marked unproved.
How `lower` came back: its code opens no handler, so its walk is the one that its proof always used (`eval/lemmas/Plain.antt`).

- **One theorem says less than on `main`.** `program-lowers` (lowered code against the tree evaluator) also leaves out runs that end with a value
  that the program threw itself (`Apart`, `lower/proofs/Front.antt`). The tree evaluator has no `throw`, so there are none; that isn't proved.
- **Only programs show** that a caught exception has Julia's fields. The driver below compares them with 1.14.0-rc1; and when every uncaught exception
  of the 271 conformance programs is sent through its value and back, all print the same but the two tuple `FieldError`s below.
- The two drivers under `docs/frontier/reviews/02/b1` are unproved: they only run and print.
- Known to differ from rc1: a tuple's `FieldError` has `Tuple` for its type, and thrown on it prints as `FieldError(Tuple, :x)`; in a printed union,
  `StringIndexError` is ordered as if it were `Core`'s; and a new instance of `Base.InvalidCharError` (a program can't make one yet) would print without `Base.`.
- Lowering has no `try`, so `verne FILE` can't run one yet.

## Building and running

```sh
tools/shell/worktree.sh .claude/worktrees/NAME origin/rfc02/next    # then, in it: user.bazelrc must name Rattle's folder
bazel build //crates/verne/...
bazel-bin/crates/verne/cli/verne/verne FILE                         # the recursion; --machine for the machine
tools/python/binary_check.py                                        # every conformance program, both evaluators, against Julia's output
bazel build //docs/frontier/reviews/02/b1/driver:handlers_unproved && bazel-bin/docs/frontier/reviews/02/b1/driver/handlers_unproved
bun tools/typescript/src/bench.ts BEFORE AFTER                      # timing two binaries, on tests/bench
docs/frontier/rfc02/timing/time.py MAIN NEXT [JULIA]                # timing, by the plan's rule
```

### First numbers with the speed stack in

User seconds, median of five interleaved rounds on one core of a quiet machine (2026-12-25, load 1 to 4 on 32 cores), by `timing/time.py`'s method.

| Program | `main` | here, recursion | here, `--machine` | `julia --compile=min` | `main`'s two copies apart |
|---|---|---|---|---|---|
| `fib(27)` | 3.80 | 0.54 (**7.0 times** faster) | 0.49 (**7.8 times**) | 0.14 | 1.7% |
| plain loop, 10 million additions | 62.5 | 4.65 (**13.5 times**) | 5.35 (**11.7 times**) | 2.09 | 0.3% |

Both count under the 3% rule. The machine takes 10% less time than the recursion on `fib` and **15% more on the loop**. Without the speed stack the two looked level there (1.02), but the gap in
seconds was about the same, 1.0 then and 0.7 now: some 70 to 100 ns an iteration, which the slow type lookups hid. Julia's own interpreter is still 4 times faster on `fib` and 2.2 times on the loop.

The branch without the speed stack took 26% longer than `main` on `fib(27)` (4.93 s). By reading, the cause is that each name read is compared with every builtin
type's whole declaration, of which there are more, with fields; the speed stack skips that for names with no capital. `Int64(x)` still pays for it.

## Merging `main` in again

Weekly, by one session: `git merge origin/main`, never a rebase, since others build on this branch. What to expect:

- **`builtins.rt` in `types`:** take either side, then run `tools/shell/julia_probe.sh tools/julia/builtin_types.jl`. Keep `main`'s types first in `TYPES`.
- **`d-eq111` in `eval/proofs/Tuples.antt`** is a generated name with a number in it, builtin types + operations (54 + 57). It moves when either does.
- **A new exception** needs a line in `reify`, in the spec and in the code, and one in `fields_in` if it should print the same when thrown on.
- **A new field of `Process`** has to be added wherever `excs = ` stands: `git grep 'excs = ' crates`.
- **A new step in `EvalIr.antt`** needs a line in `Trace.antt` (it doesn't see the trace) and in `Plain.antt` (it opens no handler).
- **When one of the parts lands on `main`,** its squashed form will conflict with the merge here. Take `main`'s side for that part's files, then put back what
  the table above decided.
