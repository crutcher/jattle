# Log of `definition`

## Forecast (written 2026-12-25, 11:45 UTC, after reading and before any file; unchanged since)

- **Size.** State, memory, step, asks, endings: 1,300 lines. Subtyping and method choice apart: 500. Checking all of it from nothing: under 20 s.
- **What computes.** The summing loop for `n = 10` on the new state in under 10 s of checking, though a state is far heavier than the toy's.
  `push!` onto a full `Vector{Int64}`: about 400 steps through 35 methods, in under 30 s. A string's length: easier.
- **Theorems.** Pausing: 40 lines. Commuting: 300, by one induction over a row's requests and not one proof a row. Collection: 200, in the form "whatever a collecting engine answers is right".
- **Primitives over a page:** six (`apply_type`, `jl_type_intersection`, `memmove` and its family, `jl_object_id`, `jl_get_binding_partition`, the printing of floats). The kill is at 15.
- **Likeliest failure.** Typed memory read through raw pointers of another type. Second: a primitive that calls back into Julia, which wants a continuation in the state.
- **What the red team will find:** at least two programs that the state can't express. My guesses: finalizers and weak references, and memory that C gave us.

## Where it stands (12:40 UTC)

The state, the step, subtyping, method choice, typed and raw memory, globals and about 60 rows of the table are written and check. Three real programs of `Base` compute on it in the checker, with rc1's answers and *our own* method choice: the summing loop (55, 919 moves), `push!` onto a full vector (43, 2,365 moves), a string's length (5, 992 moves). Commuting and collection are proved for every program over the verbs.

Not there yet: tasks and requests as rows, splatting anything but tuples, generated functions, floats, quoted code, struct and method definitions at run time; the pause theorem and the tree; the two theorems lifted from verbs to whole moves; the comparison of single rows with rc1.

## What is proved or measured, and where

| | | |
|---|---|---|
| Three runs, by `refl` | proved | `src/Examples.antt` |
| The laws of maps, for every list | proved | `src/Maps.antt` |
| `independent`: programs of two tasks that touch nothing in common can change places | proved | `src/Commute.antt` |
| `nobody_sees`: an engine that threw objects away and still answers, answers right | proved | `src/Collect.antt` |
| All of it from nothing: 2,717 declarations in 32 files, none with a hole, 2.4 s | ran, 12:35 | `./check.sh check --no-cache src` |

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

## What failed, and why

- *An immutable struct is inline if `new` always fills it* was wrong: rc1 keeps one inline with fields left out, if it has no references. Found by printing rc1's flags for 60 types.
- *A struct without references is `isbits`* was wrong too: one with a small union inside isn't.
- Names that clash with library names (`native`, `text`), helper functions that aren't `abbrev` in the library (`xor`), and a `cat` without input that waited for two minutes.

## Next step

Take in the exporter's last version (`boxed`), then the pause theorem and the tree, then the theorems for whole moves, then more programs through the exporter as a test of single rows against rc1.
