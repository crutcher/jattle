# Log of `kernel`

## Forecast (written 2026-12-25 11:27 UTC, before the work; not changed since)

What I had read: the brief, the shared rules, the toy (`BootKernel.jl`), its loans, `bold.md`, `recorded-choices.md`, `disp.jl`, and section 4c of the plan. No C source of Julia yet, and no `SHAPES.md`.

| | Question | My guess |
|---|---|---|
| F1 | The image: every module of rc1's `Base`, with types and lowered code | 80 to 150 MB, loaded in under 0.2 s; about 25,000 methods |
| F2 | Method choice, judged by the recorded choices, with specificity rules of our own | 99.5% right, none wrong, under 40 given up |
| F3 | Pure primitives: wrong at the first fuzz run | 3 rows of 60, mostly NaN bits and shifts |
| F4 | `println(1 + 1)` through `Base`'s own source | by 17:00 UTC |
| F5 | Programs of 204 that print what rc1 prints, rc1 lowering them | 165 |
| F6 | A step | 60 ns with our own values, unproved |
| F7 | The likeliest cause of failures | definitions of types and methods at run time (`_typebody!`, partitions of bindings, world ages), not printing |
| F8 | The likeliest thing to be stuck on | type intersection, and the layout of a new type |

## Where it stands

12:40 UTC: **194 of the 204 programs print what rc1 prints, none prints something else, and 10 stop with a reason.** The counts on the way: 1 (11:58), 27, 34, 138, 165, 177, 193, 194. 8 of the 10 wait for type intersection, one for the error of an ambiguous call, one for a higher step limit.

A program's text goes in, and nothing of Julia runs beside the kernel: `Base.include_string` reads it with Julia's own parser and lowerer (JuliaSyntax and JuliaLowering, from the image), and the kernel steps through their lowered code as through everything else. The loans are in [LEDGER.md](LEDGER.md).

How it is put together, in `crates/verne/kernel`:

| Where | What |
|---|---|
| `export/walk.jl`, `export.sh` | writes rc1's modules, types, methods and lowered code as one file: 107 MB, 2.3 million objects, 27,539 methods, loaded in 80 to 250 ms |
| `src/decode.rt`, `src/step.rt` | lowered code as instructions, and the loop: calls, handlers, worlds, the call cache |
| `src/dispatch.rt`, `src/matching.rt`, `src/subtype.rt` | method choice, `jl_matching_methods`, subtyping and specificity |
| `src/types.rt`, `src/types/*` | making types: `apply_type`, layouts, definitions at run time |
| `src/intrinsics.rt`, `src/pointers.rt` | the primitives, with rc1's two sets of answers |
| `src/cfuncs.rt`, `inference.rt`, `outside.rt`, `unicode.rt`, `regex.rt`, `idset.rt` | the C functions |
| `check.py` | the count |

## What is proved or measured, and where

Nothing of the kernel is proved. What ran:

- **The count:** `python3 crates/verne/kernel/check.py KERNEL IMAGE JULIA --native FOLDER tests/conformance/run tests/conformance/unsupported`. It compares standard output, and the first line of the exception that ended the program, as the toy's `check.py` does.
- **Primitives:** 1.01 million cases against rc1's compiled code and 1.07 million against its C functions, no mismatch; an earlier run had 3.9 million. `tests/intrinsics/run.sh SEED`.
- **Types:** 432,705 questions right (`apply_type`, supertypes, layouts, flags), none wrong, 8 unanswered; and all 47,875 parametric types of the image, made again from their parameters.
- **Regular expressions:** 35 patterns on 24 strings and Base's functions around them, the same as rc1's.

## Decisions, with reasons

- **K1. Memory is one flat array of 64-bit words, and an object is laid out as rc1 lays it out** (a tag word with its type, then its bytes). `SHAPES.md` wasn't there at 11:27 UTC, and the image can't be designed without this choice.
  Reasons: `Base` reads addresses (string bytes, a type's layout record, `Memory` through pointers), so a kernel of typed objects has to answer byte questions anyway; the image then *is* memory, and loading is reading a file;
  each C function can be read off Julia's C source line by line. Addresses are the same in every run (the image's place is fixed, and allocation only counts up). The price: nothing says that an address stays inside its object but our own check.
- **K2. The kernel is written in Rattle's Rust dialect** (`#![dialect(Rust)]`). There an overflow or a bad index panics, where plain unproved Rattle would run on with a wrong value.
- **K3. A value in a register is a pair: its type, and either its bits (for plain types of 8 bytes or less) or its address.** So arithmetic allocates nothing. In memory it has Julia's form.

- **K4. Three endings that never mix** (RFC 01): a Julia exception, "not supported" by name, and "gave up". A program can catch only the first.
- **K5. The front end runs as data**, instead of rc1 lowering the program: it is one loan fewer, and it costs 5 million steps for a small program. Verne's own `lower` could stand in front of the same machine later.
- **K6. `return_type` is a question that is answered when somebody looks.** Base asks inference in a few places (`collect` of a generator, `show` of a string), and mostly doesn't use the answer. A pending answer is worked out only when it is read: from the image's table of rc1's own answers if it is there, else by Julia's inference, run as data.
- **K7. rc1 has two answers for some primitives.** Compiled code fuses `muladd`, quiets a signalling NaN and leaves `typemin` for an `fptosi` out of range; rc1's C functions don't. rc1 asks C for a top-level statement that it interprets, for a call through an intrinsic's value, and when inference knows all operands. The kernel follows `jl_eval_thunk`'s own rule for the first, sees the others when the code settles them, and gives up when it can't tell.
- **K8. Equal types get one address** in the call cache. rc1 builds a fresh `NamedTuple{(:x,), ..}` or `Union` again and again, and a cache by address missed each time, so that generated functions ran again on every call.
- **K9. The call cache keeps an entry as long as no method that was added later applies to it**, which is what made `many_methods` (2,000 definitions) go from hopeless to 1.4 million steps a definition, most of them Julia's own lowerer.

## What failed, and why

- *Reading `Memory`'s fields from its element layout* (the length of a `Memory{UInt8}` was garbage). Its own two fields need a layout of their own.
- *Lowering generated functions as data, at first:* the lowerer itself needs `ntuple`, whose body is generated, by the lowerer. The image carries rc1's 176 bodies.
- *Layout records out of step with their types* gave wild writes: two exporter tables shared one hash by address. Found by the types agent's check, which makes every type again.
- *A generator in the exporter leaked its own closures into the image*, so that `#1` was `#2`.
- *`objectid` of small values*: sign-extended where C has none. The proved `base::objectid` had it right, and is used now.

## Next step

Type intersection (a subagent ports it), the error of an ambiguous call, then Julia's own test files.
