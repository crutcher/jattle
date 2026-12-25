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

**@COUNT@** The counts on the way: 1 (11:58 UTC), 27, 34, 138, 165, 177, 193, 194 (12:40), 204 (12:47).

A program's text goes in, and nothing of Julia runs beside the kernel: `Base.include_string` reads it with Julia's own parser and lowerer (JuliaSyntax and JuliaLowering, from the image), and the kernel steps through their lowered code as through everything else. What is still borrowed is in [LEDGER.md](LEDGER.md).

**Beyond the 204 the kernel isn't free of wrong answers.** An agent that was told to break it found 38 programs of its 173 for which the kernel of 12:51 printed something else without stopping. What became of them, and what a second agent found, is under [Red team](#red-team).

How it is put together, in `crates/verne/kernel`:

| Where | What |
|---|---|
| `export/walk.jl`, `export.sh` | writes rc1's modules, types, methods, method tree, lowered code and inference's answers as one file: 145 MB, 27,539 methods, 78,153 answers, loaded in 80 to 250 ms |
| `src/decode.rt`, `src/step.rt` | lowered code as instructions, and the loop: calls, handlers, worlds, the call cache |
| `src/dispatch.rt`, `src/dispatch/*`, `src/matching.rt`, `src/subtype.rt` | method choice, rc1's order of methods, subtyping, intersection and specificity |
| `src/types.rt`, `src/types/*` | making types: `apply_type`, layouts, definitions at run time |
| `src/intrinsics.rt`, `src/pointers.rt` | the primitives, with rc1's two sets of answers |
| `src/known.rt`, `src/products.rt` | which of the two it is, in a given place of a program |
| `src/tasks.rt`, `src/run.rt` | tasks as data, rc1's two threads taking turns; how a program ends |
| `src/answers.rt`, `src/inference.rt` | rc1's answers of type inference, and what inference asks of C when it runs as data |
| `src/cfuncs.rt`, `outside.rt`, `gmp.rt`, `regex.rt`, `unicode.rt`, `idset.rt`, `expand.rt` | the C functions |
| `check.py` | the count |

## What is proved or measured, and where

Nothing of the kernel is proved. What ran:

- **The count:** `python3 crates/verne/kernel/check.py KERNEL IMAGE JULIA --native FOLDER tests/conformance/run tests/conformance/unsupported`. It compares standard output, and the first line of the exception that ended the program, as the toy's `check.py` does, with rc1 at `-O1`. A stop after output that rc1 doesn't print counts as wrong.
- **Primitives:** 1,012,905 and 810,336 cases against rc1's compiled code and 858,455 against its C functions, no mismatch; about 2% have a NaN whose bits rc1 leaves to chance, and there any NaN counts as right. `tests/intrinsics/run.sh SEED SCALE MODE`.
- **Base's elementary functions:** 57 functions of one and 16 of two arguments, on `Float64`, `Float32` and `Float16`, bit for bit: `tests/math/sweep.sh KERNEL IMAGE JULIA OUT COUNT`.
- **Types:** 432,705 questions right (`apply_type`, supertypes, layouts, flags), none wrong, 8 unanswered; all 47,875 parametric types of the image, made again from their parameters; 860,071 random pairs each for subtype, equality and specificity, and 83,017 intersections, none wrong.
- **The choice of methods:** 7,589 of the 7,589 recorded choices.
- **The order of `methods(f)`:** 7,289 names of Base with `Vararg{Any}`, 38,818 narrower questions, and 52,095 lists of random programs that add, replace and delete methods: none differs.
- **Regular expressions:** 20,720 random pairs of pattern and subject, none differs; 7,280 more were refused by name.
- **`BigInt`:** 27,019 lines of output in 11 programs, the same.
- **Julia's own test files:** @SUITE@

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

- **K10. A task is data:** its frames, registers and handlers, moved aside while it waits. rc1 starts with two threads (the program's in the pool `:interactive`, one in `:default` for `Threads.@spawn`), and a program can see that; here one runs at a time, and the other has its turn where a task waits. That is one of the orders that rc1 allows.
- **K11. rc1's answers of type inference come with the image**, and an answer ends when a method that is added later could change a call it rests on, as in rc1. Before that, `collect` of a generator took 550 million steps, and now 18 million. An answer says too whether rc1 would inline the function: without that, inference didn't try constants, and gave wider types than rc1 (found by Julia's own tests).
- **K12. The reference is rc1 at `-O1`, and rc1 at `-O2` prints other digits.** At `-O2` it sums a `@simd` loop in another order: `sum([1/x for x in 1:20])` ends in ..682 at `-O1` and in ..6824 at `-O2`. The kernel adds in the order of the program, as `-O1` does.
- **K13. When a `muladd` rounds once.** Three rules, each found by looking at rc1's machine code: code in rc1's image fuses; code that rc1 compiles while the program runs fuses at `-O2`, but at `-O1` only where LLVM's quick instruction selection isn't used, which is sure only for a function without a branch; and nothing fuses where the same function also computes the plain product of the same two operands, since LLVM keeps one product for both. The kernel follows the operands and the products back through the running code (`known.rt`, `products.rt`), answers where that settles it, and else gives up.
- **K14. `@fastmath` answers only where rearranging can't show**: whole numbers, or one operation by itself. A chain gives up.
- **K15. A NaN whose bits rc1 leaves to chance** (two different NaNs meet) has a mark of its own. It prints as `NaN`, and a question about its bits or its sign gives up.
- **K16. The end of a program is part of it:** `atexit` hooks, finalizers, `exit(n)`, `@main` and the status. The kernel's own stop has status 70.

## What failed, and why

- *Reading `Memory`'s fields from its element layout* (the length of a `Memory{UInt8}` was garbage). Its own two fields need a layout of their own.
- *Lowering generated functions as data, at first:* the lowerer itself needs `ntuple`, whose body is generated, by the lowerer. The image carries rc1's 176 bodies.
- *Layout records out of step with their types* gave wild writes: two exporter tables shared one hash by address. Found by the types agent's check, which makes every type again.
- *A generator in the exporter leaked its own closures into the image*, so that `#1` was `#2`.
- *`objectid` of small values*: sign-extended where C has none. The proved `base::objectid` had it right, and is used now.

- *A stub that lied:* `atexit` hooks, finalizers and `exit(n)` were accepted and forgotten, `readline()` gave an end of file, `Symbol("a\\0b")` was cut at the zero. All three broke my own rule about stubs, and I hadn't noticed: the 204 programs never ask.
- *`fma` by openlibm's algorithm.* It isn't correctly rounded near powers of two and near zero, and rc1's compiled code uses the processor's. The fuzzer found it within the hour, because I ran it again after the change.
- *The checker's cache of rc1's results went by file name*, and hid that my own script for rc1's side used up two closure numbers in `Main`. It goes by content now.
- *Hexadecimal floats* (`0x1p-53`) weren't read. Julia's parser caught its own error and logged it, so the program ran on with a message on standard error.

## Red team

@RED@

## Next step

@NEXT@
