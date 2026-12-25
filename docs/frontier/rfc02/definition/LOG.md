# Log of `definition`

## Forecast (written 2026-12-25, 11:45 UTC, after reading and before any file; unchanged since)

- **Size.** State, memory, step, asks, endings: 1,300 lines. Subtyping and method choice apart: 500. Checking all of it from nothing: under 20 s.
- **What computes.** The summing loop for `n = 10` on the new state in under 10 s of checking, though a state is far heavier than the toy's.
  `push!` onto a full `Vector{Int64}`: about 400 steps through 35 methods, in under 30 s. A string's length: easier.
- **Theorems.** Pausing: 40 lines. Commuting: 300, by one induction over a row's requests and not one proof a row. Collection: 200, in the form "whatever a collecting engine answers is right".
- **Primitives over a page:** six (`apply_type`, `jl_type_intersection`, `memmove` and its family, `jl_object_id`, `jl_get_binding_partition`, the printing of floats). The kill is at 15.
- **Likeliest failure.** Typed memory read through raw pointers of another type. Second: a primitive that calls back into Julia, which wants a continuation in the state.
- **What the red team will find:** at least two programs that the state can't express. My guesses: finalizers and weak references, and memory that C gave us.

## Where it stands

## What is proved or measured, and where

## Decisions, with reasons

## What failed, and why

## Next step
