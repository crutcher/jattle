# handlers: `try` and `catch` on two evaluators, a proved model

The model behind [RFC 02, handlers](../../rfcs/02-handlers.md) (#1637). It is all spec and proof, with no code.

**Use it when:** you add handlers to `crates/verne/eval`, and want the shapes and the order of the proofs.

**Not for:** running Julia. Values are numbers, and there are only the statements that `try` needs.

## What is in it

- `specs/Lib.antt`: one step (`s_step`), what an activation does with a throw (`catch_in`), the recursion
  (`run_with`, `runner`) and the machine (`move`, `unwind`). Names are `EvalIr.antt`'s where the thing is.
- `lemmas/Agree.antt`: `move-above`, and `sim`: at every depth and fuel, the machine ends as the recursion does,
  with the same process.
- `lemmas/Laws.antt`: no handler takes a limit (`limit-ends`); a handler is closed before its block runs
  (`catch-closes`); more fuel changes nothing in a run that ended (`mono`, `any-fuel`); popping callers lowers
  the machine's measure (`unwind-weight`).
- `lemmas/Cases.antt`: programs run on both evaluators by computation.

## What it leaves out

- `sim` says that the machine reaches its end in some number of moves. That `weight` moves are enough is proved
  here only for the new part, `unwind`; `main` has the rest (`move-weight`).
- The callers are innermost first here, and last on `main`.
- `:leave` takes a count, where the IR names the statements. Lowering isn't modelled, nor is `enter` with a scope.

## How it is checked

```sh
bazel build //docs/frontier/reviews/02-handlers:handlers
python3 tools/python/plant.py docs/frontier/reviews/02-handlers/plants.json
```

The second plants eight bugs, one at a time, and the build refuses each.

## What Julia does

Julia 1.14.0-rc1 on [julia/](julia), in [expected.txt](julia/expected.txt) without stack traces and hints. The
number that a program prints is the one its case in `Cases.antt` says.

| File | What it shows |
|---|---|
| `deep.jl` | a throw two calls down, caught at the top, which goes on |
| `finally.jl` | `finally` runs before the outer `catch` |
| `caused_by.jl` | a throw in a catch block leaves the `try`, and the first exception is reported with it |
| `rethrow.jl` | `rethrow()` is the same exception, with no "caused by" |
| `store.jl` | a refused store of a call's value is caught in the caller |
| `world.jl` | a catch block runs in the world of its `enter`: a method defined in the `try` is too new. After `:leave` it isn't |
| `leave_two.jl` | `break` closes both `try`s that it leaves |
| `overflow_caught.jl` | Julia's own stack overflow, caught at top level |
| `overflow_elided.jl` | compiled, the same `try` is dropped, so the overflow isn't caught; and 400,000 nested calls run |

What `try` lowers to, by `code_lowered` (`f(x) = try; g(x); catch e; h(e); end`, then with `finally; h(x)`):

```
1 ─ %1 = enter #4                        1 ─ %1  = enter #4
2 ─ %2 = Main.g                          2 ─       @_3 = -1
│   %3 = dynamic (%2)(x)                 │   %3  = Main.g
└──      $(Expr(:leave, :(%1)))          │         @_4 = (%3)(x)
3 ─      return %3                       │         @_3 = 1
4 ┄ %6 = $(Expr(:the_exception))         └──       $(Expr(:leave, :(%1)))
│        e = %6                          3 ─       goto #5
│   %8 = Main.h                          4 ┄ %8  = Main.h
│   %9 = dynamic (%8)(e)                 │         dynamic (%8)(x)
│        $(Expr(:pop_exception, :(%1)))  │         dynamic Base.rethrow()
└──      return %9                       │         $(Expr(:pop_exception, :(%1)))
                                         └──       return nothing
                                         5 ─ %13 = Main.h
                                         │         dynamic (%13)(x)
                                         │   %15 = @_4
                                         └──       return %15
```

A `break` out of two `try`s is `$(Expr(:leave, :(%5), :(%3)))`, the innermost first.
