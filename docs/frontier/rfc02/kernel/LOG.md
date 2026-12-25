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

**Against the result** (added at the end):

| | Guess | Result |
|---|---|---|
| F1 | 80 to 150 MB, under 0.2 s, about 25,000 methods | 145 MB (27 MB of it answers of inference), 0.08 to 0.25 s, 27,539 methods |
| F2 | 99.5%, none wrong, under 40 given up | all 7,589, none given up |
| F3 | 3 rows of 60 wrong at the first fuzz run | **can't be scored:** I didn't write down the first run. The first one that I kept has 82 rows and none wrong; a later change broke `fma`, and the fuzzer found it |
| F4 | by 17:00 UTC | 11:58 |
| F5 | 165 of 204 | 204 |
| F6 | 60 ns a step | 17 to 40 ns, a hint on a busy machine |
| F7 | definitions of types and methods at run time | wrong: single missing C functions and forms, then type intersection |
| F8 | type intersection, and the layout of a new type | half right: 8 of the last 10 programs waited for intersection; layouts went well |

## Where it stands

15:57 UTC, commit `3d531416`: **204 of the 204 programs print what rc1 prints, none prints anything else, and none stops.** The median takes 8,116,640 steps, `many_methods` 6.4 billion. The counts on the way: 1 (11:58 UTC), 27, 34, 138, 165, 177, 193, 194 (12:40), 204 (12:47).

A program's text goes in, and nothing of Julia runs beside the kernel: `Base.include` reads it with Julia's own parser and lowerer (JuliaSyntax and JuliaLowering, from the image), and the kernel steps through their lowered code as through everything else. What is still borrowed is in [LEDGER.md](LEDGER.md).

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
- **Base's elementary functions:** 54 functions of one and 16 of two arguments, on `Float64`, `Float32` and `Float16`, bit for bit: `tests/math/sweep.sh KERNEL IMAGE JULIA OUT COUNT`.
- **Types:** 432,705 questions right (`apply_type`, supertypes, layouts, flags), none wrong, 8 unanswered; all 47,875 parametric types of the image, made again from their parameters; 860,071 random pairs each for subtype, equality and specificity, and 83,017 intersections, none wrong.
- **The choice of methods:** 7,589 of the 7,589 recorded choices.
- **The order of `methods(f)`:** 7,289 names of Base with `Vararg{Any}`, 38,818 narrower questions, and 52,095 lists of random programs that add, replace and delete methods: none differs.
- **Regular expressions:** 20,720 random pairs of pattern and subject, none differs; 7,280 more were refused by name.
- **`BigInt`:** 27,019 lines of output in 11 programs, the same.
- **The examples in the documentation of Base,** as programs, each input at top level and shown as the REPL would: 1,008 programs with 3,263 inputs: **929 the same, 77 stopped by name, 2 differ** (a number that was never set, and a child process whose line comes first). `tests/docs/docs.py KERNEL IMAGE JULIA OUT`.
- **Type inference as data:** 346 questions on 36 small functions that a program defines, each for the type, the exception type and the effects: none differs. Two of six runs stop at `Dict(x => 1)`, by an `fptoui` that rc1 has two answers for. `tests/programs/inferred.jl`.
- **The signature that a method is compiled for** (inference asks for it): 13,500 random calls over 40 functions, both forms, none differs. `tests/programs/compilable.jl`.
- **Julia's own test files:** the 20 files of the list that the toy passes whole. The kernel passes 10 of them whole, 10,484 tests, and no statement that it finishes differs. The others stop at `llvmcall` (5 statements), `BigFloat` (4), memory counts (3), files (2), a regular expression on a string that isn't UTF-8, and time. `tests/suite/suite.py`.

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

- *Equal types with one address.* "No program can tell them apart" stood in the code as a reason, and it was wrong. It cost wrong printing, wrong inference and some doubt about type intersection, which was right.
- *A stub that lied:* `atexit` hooks, finalizers and `exit(n)` were accepted and forgotten, `readline()` gave an end of file, `Symbol("a\\0b")` was cut at the zero. All three broke my own rule about stubs, and I hadn't noticed: the 204 programs never ask.
- *`fma` by openlibm's algorithm.* It isn't correctly rounded near powers of two and near zero, and rc1's compiled code uses the processor's. The fuzzer found it within the hour, because I ran it again after the change.
- *The checker's cache of rc1's results went by file name*, and hid that my own script for rc1's side used up two closure numbers in `Main`. It goes by content now.
- *Two more stubs that lied,* found by Julia's own tests and then by looking at every C function that answers with a constant. `jl_normalize_to_compilable_sig` always said `nothing`, so inference threw a `TypeError` in `round.(Union{Int,Missing}, x)`.
  `jl_is_in_pure_context` always said no, so that a generator could `eval`, switch tasks and ask for reflection, which rc1 refuses. Both are ported now.
- *A quick count that counted another kernel.* From 15:02 to 15:37 my script for quick counts copied the kernel from a folder that didn't exist, and went on with an older one. So four "still 203 of 204" said nothing about the changes before them, and one full count was thrown away. The median, equal to the last step each time, was there to be seen.
  The script takes the kernel's path now, stops at the first error, and writes down the checksum; the full counts of 15:22, 15:30 and later were made with the right kernels.
- *`fieldoffset(Memory{Int}, 1)`* read the layout of the elements, the trap of the first line here once more. The program that shows it had always run out of time, and "out of time" was read as "fine".
- *Lowered code didn't know of its own `Vararg`:* C copies two marks from the method into the code, and I had left that out. So inference took `f(x...) = x` for a function of one argument. With another number of arguments it stopped, and with just one it gave a wrong type, without a word.
  Neither the 204 programs nor two red teams met it. Julia's own test of `Base.Fix` did.
- *A generated function whose generator throws* passed that error on. rc1 runs the plain body, if there is one, and so `ntuple(f, Val(1:2))` is a `TypeError`.
- *`@nospecialize` was dropped* for methods that a program defines itself. A field of the method shows it, and inference uses it.
- *Hexadecimal floats* (`0x1p-53`) weren't read. Julia's parser caught its own error and logged it, so the program ran on with a message on standard error.

## Red team

Two fresh Opus agents, each with the claim and the files and without my reasons, were asked to break "it never prints a wrong answer". Both did.

**The first** (kernel of 12:51 UTC, 173 programs): 38 printed something else without a stop. The causes, by weight: stubs that lied (`atexit`, finalizers, `exit(n)`, `readline`), `muladd` rounded once where rc1 rounds twice, the order of `methods(f)`, compiled code's NaN bits, weak checks of atomic orderings, `Sys.MACHINE`. All fixed or turned into a stop. With the kernel of 15:20 UTC all 173 ran again: **149 the same, 24 stopped by name, none wrong.**

**The second** (kernel of 14:10, 159 programs, other corners): 35 differed. Eleven causes:

| | What | Now |
|---|---|---|
| W1 | `:(x in y)` printed as `in(x, y)`: the two words had no precedence in the table | fixed |
| W2, W3 | `@__FILE__` relative, `Base.source_path()` empty, and with them **`include("sub.jl")` looked in the wrong folder** | fixed: a program starts through `Base.include` |
| W4 | `current_exceptions(task)` gave the current task's | fixed |
| W5 | `exit` in an exit hook after another task had called `exit`: rc1 goes on with the program | stops |
| W6, W7 | `invoke`: errors of other types and texts, a crash for `invoke(f, 1)` | fixed, now line by line from C |
| W8 | **types that are `===` were taken for one another in calls**, and `T.var` told them apart; the same mistake made inference throw inside `methods` of a factorization | fixed: only the call cache's keys are shared |
| W9, W10 | atomic orderings of fields and globals not checked | fixed, from C |
| W11 | too few or too many arguments of a builtin; one read a register of an earlier call | fixed: one table of counts |

Its folder has 161 programs now. With the last kernels all ran again, the slow ones with up to 15 minutes: **121 the same, 33 stopped by name, 7 differ:** three print a number that was never set, two call `Core._svec_len(1)`, one races two threads, and one prints an alias that rc1's compiler merged (below).

**What it says of the method.** The 204 programs test the common path of nearly everything and the edges of nearly nothing. The examples in Base's documentation are the better yardstick: nobody chose them for this, there are a thousand, and they take five minutes. I should have used them from noon on. Both agents found in half an hour what 204 green programs hid, and most of it was in the checks that C code makes before it does its work. So: a port of a C function starts with its checks, and a count of programs is no measure of wrong answers.

**What is left and known** (rc1 itself leaves it to chance or to its optimizer):

- `Core.println` writes past Base's own buffer in rc1, so its line can come first. It stops here.
- Two literals in one compiled statement that are `===`, but have type variables of their own: rc1's compiler merges them, which shows in how Base prints an alias.
- `Core._svec_len(1)` and the like, where compiled code checks nothing.
- Which of two threads prints first.
- Fields that were never set (`undef` numbers): 0 here, anything in rc1.

## Next step

- **The remaining stops, by how often they were met:** `BigFloat` (MPFR), backtraces, `llvmcall` (seven short texts of LLVM code for `rand` of a long array), memory counts, `macroexpand` for macros with names of their own.
- **Fewer loans:** build the image from `Core` alone by running `Base`'s source on the kernel. The lowerer runs, definitions of types and methods run; what is missing is `Core`'s own start (`boot.jl`) and a day of machine time at 25 ns a step, or native code for the call path.
- **A judge for `definition`:** the kernel and the definition answer the same questions. A comparison of the two on random calls of the primitives and of method choice costs little, and would find in each what rc1's own noise hides.
