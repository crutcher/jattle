# Log of `definition`

## Forecast (written 2026-12-25, 11:45 UTC, after reading and before any file; unchanged since)

- **Size.** State, memory, step, asks, endings: 1,300 lines. Subtyping and method choice apart: 500. Checking all of it from nothing: under 20 s.
- **What computes.** The summing loop for `n = 10` on the new state in under 10 s of checking, though a state is far heavier than the toy's.
  `push!` onto a full `Vector{Int64}`: about 400 steps through 35 methods, in under 30 s. A string's length: easier.
- **Theorems.** Pausing: 40 lines. Commuting: 300, by one induction over a row's requests and not one proof a row. Collection: 200, in the form "whatever a collecting engine answers is right".
- **Primitives over a page:** six (`apply_type`, `jl_type_intersection`, `memmove` and its family, `jl_object_id`, `jl_get_binding_partition`, the printing of floats). The kill is at 15.
- **Likeliest failure.** Typed memory read through raw pointers of another type. Second: a primitive that calls back into Julia, which wants a continuation in the state.
- **What the red team will find:** at least two programs that the state can't express. My guesses: finalizers and weak references, and memory that C gave us.

## Where it stands (13:40 UTC)

The state, the step, subtyping, method choice, and about 260 of the 423 primitives are written and check from nothing in 3.4 s. Tasks, requests, exits, exceptions, floats, definitions at run time, imports, macros' quoted code, generated functions, finalizers, weak references, identity tables and windows onto memory are in. What C calls back into Julia is a prelude in Julia, compared with rc1's own C code in 12,039 cases.

**The main test is `tools/compare.py`:** 290 small programs of `Base` (text, values, control), run by the checker on this definition with our own method choice, and compared with rc1. Two rounds so far; each found real errors, which are repaired. The count of the last round stands under "Checks".

Red team 1 found 13 programs that the state couldn't express; what became of each is below. Red team 2, a cold reader, is reading.

Pages for the morning: `ARCHITECTURE.md`, `DECISIONS.md`, `SHAPES.md`.

## What is proved or measured, and where

| | | |
|---|---|---|
| Four runs of real `Base` code, by `refl` or by `tools/compare.py` | proved, ran | `src/Examples.antt` |
| The laws of maps, for every list | proved | `src/Maps.antt` |
| `independent`: programs of two tasks that touch nothing in common can change places; `moves`: the same for whole moves of two threads | proved | `src/Commute.antt`, `src/Moves.antt` |
| `nobody_sees`: an engine that threw objects away and still answers, answers right; the same for whole moves | proved | `src/Collect.antt`, `src/Moves.antt` |
| `paused`: a run that was stopped after any move goes on as if it hadn't been | proved | `src/Meaning.antt` |
| For every engine with a `decode`: what it said is a beginning of what the run says; if it ended, the run ends so; if the run ends, so does the engine with room; two engines agree (one thread, a world that answers) | proved | `src/Driven.antt` |
| All of it from nothing: 44 modules, 5,728 declarations, none with a hole, 3.4 s | ran, 13:36 | `./check.sh check --no-cache src` |
| 6,228 random operations on bits and 9,479 on floats: none differs from rc1's compiled code | ran | `tools/fuzz_bits.jl`, `tools/fuzz_floats.jl` |
| `objectid` of symbols and strings, 17 cases: as rc1 | ran | `src/Hash.antt` |
| The prelude: 12,039 comparisons with rc1's C code, identity tables place by place | ran | `prelude/test.jl` |

## Decisions, with reasons

1. **Values are trees, not bytes.** `===` is then equality, and a proof about `Base` never meets a layout. *Lost:* bytes everywhere, as in C. The price: raw pointers need a function from cells to bytes and back (`Bytes.antt`, `Memory.antt`), and `Base` uses them more than I had thought: `push!` reads the runtime's layout record of a struct through a pointer.
2. **A `ref` carries its type.** Dispatch reads no memory, and a `Memory` over a `String` is the same object seen at another type.
3. **A pointer is a place and an offset.** Symbols and layout records are places by their content, so asking for one writes no table. *Lost:* pointers as numbers.
4. **Addresses as numbers** come from the maker's stretch, 16 bytes of header and then the object. A child gets one part in k + 2 of what its parent has left. If a stretch is full, the object has no number, and only a program that asks ends. Letters, layouts and C functions have a number hashed from what they are, in the upper half.
5. **Names are (maker, count).** *Lost:* the heap's length; the address as the name; a tree of tasks.
6. **Maps are lists in the order of names,** and their laws hold for every list, ordered or not: no invariant to carry. *Lost:* functions in the state (the kill test); a balanced tree (the invariant).
7. **Types are terms over numbered declarations.** rc1 makes struct types whole since `jl_resolve_typegroup`, so nothing has to be patched later.
8. **World w is the first w events** of one list. *Lost:* ranges on each entry. rc1 has one kindness that breaks "an older world never changes": a constant that nobody had declared can be read by older code, with a warning. It's in, as a rule of its own (`Globals.later`).
9. **Defining clashes with every question about definitions.** Coarse on purpose.
10. **A frame holds its body whole.** No store of code.
11. **No continuation in the state.** A caller stands at its statement. Primitives that call back into Julia become a small prelude in Julia.
12. **A request runs its statement again, with the answer in hand.** It works because only C functions ask, and a C call is always a statement of its own.
13. **A row is a program over few verbs** (`Do`), done whole. Commuting and collection are proved once, by induction over programs, and not for each of 390 rows. *Lost:* rows as functions on the state.
14. **Limits stay outside the step.** One input, "throw this into that task", serves Ctrl-C and a host that wants to show a limit as an exception.
15. **Collection: an engine that misses an object stops.** So nothing has to be proved about reachability for its answers to be right. That it never stops needlessly is the engine's own theorem.
16. **Bounds are always checked,** as rc1's own runtime does; `boundscheck` is true.
17. **New plain memory is zero bytes,** where rc1 has garbage. An empty Memory is a new object each time, where rc1 has one for each type: `===` can see that. To repair or to report.
18. **Inference is no oracle:** `return_type` is Julia code of the image, and is run.
19. **A makers' map apart from tasks,** so that a lane of a loop can be one.
20. **Finalizers and weak references are the prelude's own data,** the newest first. That a collector ran one early is an input, `happens n`: the task runs the prelude's `on_event n` between two statements and goes on.
21. **A task's first call is the prelude's `start_task(t)`,** which never comes back; so only the main task's stack may empty.
22. **Five C functions of our own,** for the prelude: wait for an event, leave, run this code, note something about a task.
23. **A program's `CodeInfo` is an ordinary object** and is read once, when it's used. rc1's recorded choices of methods are gone.
24. **Floats are Rattle's own IEEE library,** with one NaN. `muladd` is fused, as rc1's compiler does and its interpreter doesn't. A float that doesn't fit an integer goes to the nearest end, and NaN to 0; rc1's answer there depends on the machine. `@simd` sums run in order.
25. **A `Bool` is a byte to operations on integers,** and an answer keeps its lowest bit.
26. **`objectid` hashes how a value is written,** so what is `===` has the same. For symbols and strings it's rc1's own number. For all else rc1's depends on when Julia was built, so ours differs, and so does the order of a `Dict` with types, functions or plain structs as keys.
27. **Types made in steps** take events of their own (`sets_super`, `sets_types`).
28. **Atomic orders are checked, and all behave as the strongest.**
29. **A Memory over somebody else's bytes is a small object that holds a pointer and a count.** Rows look through it to the cell below where the types agree, and through bytes where they don't. *Lost:* a second kind of object in the state.
30. **A copy of whole cells copies cells, not bytes,** so what has no bytes (references, pointers) goes along.
31. **A number finds its object again** (`whose`), so pointers survive as bytes; it reads what every `make` writes, so it clashes with making.
32. **A maker that runs out takes a new stretch** from a counter in the state (`room`); only two makers that both run out clash.
33. **rc1's rule for overlapping signatures is copied case by case** (`Specific.antt`), with a third answer, "can't tell".

## What became of red team 1's findings

| | |
|---|---|
| 1 pointers as numbers, `Cstring`, bytes | repaired: 30, 31, and `Cstring` keeps its place |
| 2 windows, 11 a Memory over a String | repaired: 29. A String that rc1 cuts short in place stays long here |
| 3 a chain of 37 tasks has no addresses | repaired: 32 |
| 4 nothing can happen to a running task but a throw | repaired: `happens`, 20 |
| 5 generators run at every call | repaired: the prelude keeps the code |
| 6 `@overlay` methods seen by all | repaired: `Method.table` |
| 7 another task's exceptions | repaired: two hidden cells of the `Task`; as arrays with traces they aren't written yet |
| 8 traces without types | repaired in the shape: `Spot` |
| 9 no row knows its thread | repaired: `Thread.number`. A run still starts with one thread, rc1 with two |
| 10 the floating-point mode | answered: `set_zero_subnormals` says that the processor can't, which Julia allows |
| 12 the order of some `Dict`s | stays: 26 |
| 13 padding bytes; the address of a boxed immutable | the second stops now; the first is still silent |
| Clauses | repaired: finalizers that put themselves back, worlds of finalizers and generators, varargs of generators, the pair's type, elements of 16 bytes, a `Bool` of 3, `typemax` as a world, constants that are younger |

## What failed, and why

- *An immutable struct is inline if `new` always fills it* was wrong: rc1 keeps one inline with fields left out, if it has no references. Found by printing rc1's flags for 60 types.
- *A struct without references is `isbits`* was wrong too: one with a small union inside isn't.
- *Floats and a `NaN`'s sign*: `0.0/0.0` has the sign bit set on x86. We have one NaN.
- *A task's stretch of addresses halves with every child:* 37 levels, and it's gone.
- A commit went out unchecked (8d0c6218, a reserved word). Since then everything is checked before a commit.
- A comparison with rc1 ran on files that were being edited, and said nothing. It runs on a copy of a commit now.
- Names that clash with library names (`native`, `text`), helper functions that aren't `abbrev` in the library (`xor`), and a `cat` without input that waited for two minutes.

## Next step

Read the third round of the 290 programs and repair; take in the exporter's questions about types with rc1's answers, the lanes, and the cold reader's findings; then the table's open cells, ten rows in full, a fresh attack on the main claim, and the report.
