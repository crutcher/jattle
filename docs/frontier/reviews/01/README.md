# RFC 01 review: experiment files

What the review of [RFC 01](../../rfcs/01-honest-outcomes.md) ran, on 2026-12-23. Scratch: nothing here is
built by Bazel.

| File | What it shows | How to run |
|---|---|---|
| `toy/src/Lib.antt` | Fuel monotonicity with a toy `try`: false with today's `Outcome` (`no-mono-a`), proved with `aborted` (`mono-b`) and with a `catchable` test in the handler (`mono-c`) | `ANTT=PATH/TO/antt toy/check.sh` (30 declarations admitted). It writes `antt-project.json`, which mounts the Rattle checkout's `antt/lib` by absolute path. |
| `count.py` | Lines that build `unsupported`, examine a limit, or split an `Outcome`, the step monad or a `Result`, by crate and kind of file | `python3 docs/frontier/reviews/01/count.py [COMMIT]` from the repository (default `7f00e9a`) |
| `gadget.jl` | The PLDI 2024 gadget overflows Julia's subtyping, its dispatch and its method definition, each catchable | `julia +1.14.0-rc1 gadget.jl sub` (or `dispatch`, `define`), a fresh process each time |
| `depth.jl` | Julia 1.14's recursion depth against Verne's 100,000 | `julia +1.14.0-rc1 depth.jl 150000` |
| `showerror.jl` | `showerror` is a method a program extends, and Julia's uncaught report calls it | `julia +1.14.0-rc1 showerror.jl` |

`julia` here is the reference, 1.14.0-rc1, run as `julia +1.14.0-rc1` (through juliaup); plain `julia` on the review's machine was 1.12.6.
