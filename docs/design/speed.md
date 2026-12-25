# Speed: where the time goes

How fast `verne` runs a program, what the time is spent on, and how to measure both again. Speed isn't
a goal that competes with being right (`docs/SPEC.md`), so what is here changes no contract. The plan
for later is frontier RFC 10 (#920); this page is its first stage (#1173).

## How fast it is

CPU seconds on the programs in [`tests/bench`](../../tests/bench/README.md), each the median of 11 runs
that took turns, on 25 December 2026: `main` at `cbaa0884`, then with each change here added in turn. Julia
is `julia --compile=min`, its own interpreter, and 0.02 s of each of its times is its start.

| Program | What it does | At first | O3 | Names | Arguments | Julia |
|---|---|---|---|---|---|---|
| `nested` | 400,000 turns of integer arithmetic | 3.53 | 1.72 | 0.34 | 0.27 | 0.17 |
| `collatz` | 388,000 turns with a branch | 3.70 | 1.78 | 0.36 | 0.29 | 0.29 |
| `fib` | 243,000 calls of one method | 1.31 | 0.64 | 0.23 | 0.20 | 0.08 |
| `dispatch` | 90,000 calls among four methods | 0.39 | 0.20 | 0.10 | 0.09 | 0.05 |
| `fields` | 50,000 turns that set a mutable struct's fields | 0.55 | 0.26 | 0.09 | 0.08 | 0.14 |
| `many_functions` | 2,000 calls, with 500 other functions defined | 0.79 | 0.51 | 0.51 | 0.51 | 0.06 |

`cbaa0884` doesn't have #1092. On `main` at `bbcc5259`, which does, `many_functions` takes 0.07 s before
these changes and 0.04 s after them, and the other programs take about the same as above.

## Where the time goes

What the processor was running when sampled about a thousand times a second, by the function it was in,
before any of the changes here.

| | `nested` | `fib` | `dispatch` |
|---|---|---|---|
| Looking for a name among the builtin types | 50% | 43% | 35% |
| Copies, and memory taken and given back | 34% | 33% | 30% |
| The evaluator: statements, operands, calls | 6% | 7% | 6% |
| Dispatch: a call's type, `<:`, the method table | 0% | 8% | 23% |
| Other names: globals, a builtin by its name | 4% | 5% | 3% |
| The builtins' own work | 5% | 4% | 3% |

Three things stand out, and none of them is the evaluator's own work.

- **`+` was looked up as a type.** Lowering writes `a + b` as a call of the global `Main.+`. Main has none,
  so `base_name` asks what Base gives, and it asks `type_value` first. That built the declaration of each
  of the 36 builtin types, name and all, to compare it with `+`. Every operator paid this on every turn.
  Now a name that doesn't start with a capital is no type's, and isn't searched for.
- **Arguments were copied in case of an error.** A `MethodError` lists the call's arguments, so
  `builtins::call` copied them before it knew whether there was an error. A sum or a comparison did it
  twice, once for the call and once for its step of the fold. Now only an error copies them.
- **`verne` was a dev build.** It is built at O3 now, which the same theorem proves. The step that compiles
  it takes 3.8 s, not 3.5, of the 12 s that an edit in `cli` takes to rebuild. Optimizing all the crates as
  one (`whole_program`) gained nothing that could be measured once the rest was done, so it is off.

## What is left

The same profile after these changes, of a dev build as before. No single thing stands out in a loop.

| | `nested` | `fib` | `dispatch` |
|---|---|---|---|
| Looking for a name among the builtin types | 0% | 0% | 0% |
| Copies, and memory taken and given back | 22% | 31% | 23% |
| The evaluator: statements, operands, calls | 32% | 21% | 15% |
| Dispatch: a call's type, `<:`, the method table | 0% | 23% | 49% |
| Other names: globals, a builtin by its name | 26% | 15% | 6% |
| The builtins' own work | 20% | 10% | 6% |

- **A call in a big program** looks at every method of the program, which #1175 is about. Until #1092 it
  also read the whole type store for each method, which was most of the time of `many_functions`.
- **A builtin's name** is looked up six times in each call of an operator. Looking it up twice, once to read
  it and once to run it, was tried in a build without proofs, and made `nested` and `collatz` about 7%
  faster. It changes proofs too, so it waits until the rest is faster.
- Beyond that, the next large step for a loop is to resolve names before it runs, which is a new form of the
  code and a proof about it (#920).

## How to measure it again

```sh
bazel build //crates/verne/cli/verne && cp bazel-bin/crates/verne/cli/verne/verne /var/tmp/before
# make the change, and build again
bun tools/typescript/src/bench.ts --julia /var/tmp/before bazel-bin/crates/verne/cli/verne/verne
```

The binaries take turns, so a busy machine slows them all alike. Say a change is faster only with such a
before and after. The slowest run of a program here was up to a quarter over its fastest, at load averages
from 1 to 10 on 32 CPUs. `bench.ts` times whole programs from outside; to time a Rattle function from
inside, use `crates/rattle/bench` (#1063).

The profile above was taken by stopping a dev build about a thousand times a second and noting the function
it was in. Where the machine allows it, `perf record` and `perf report` do the same. The binary names its
functions but has no unwind tables, so trust a function's own time, not the time under it.
