# World age: a survey of Julia 1.14, and M7's model

The issue is #351, under M7 (#26). This page records how Julia 1.14.0-rc1 decides which methods and
global bindings a call can see. It follows from the 1.14.0-rc1 source (`src/gf.c`, `src/toplevel.c`,
`src/interpreter.c`, `src/module.c`, `src/method.c`), from JuliaLowering as 1.14 ships it, and from
Belyakova et al., *World Age in Julia* (OOPSLA 2020; "Juliette"). Each behaviour quoted below was
probed under 1.14.0-rc1. Line numbers are approximate.

## Juliette, the reference semantics

The state is a method table and a term. There is no counter: a world is a frozen copy of the table,
written into the term as `⦇e⦈_M`.
- **Defining a method** extends the table (E-MD).
- **A call in global context** snapshots the current table (E-CallGlobal).
- **A call inside a snapshot** dispatches in it (E-CallLocal). Among methods with type-equal
  signatures, the newest wins (`latest`).
- **`eval` and `invokelatest`** wrap their call in a fresh snapshot.

The paper proves progress and determinism, and the soundness of the compiler's table optimizations.
An interpreter needs only the first two. Its nine litmus tests (Appendix A) are good seeds for
conformance.

Juliette idealizes 1.14 in three ways:
- **It has no globals or `const`s.** 1.14 gives bindings world ranges too (below).
- **It snapshots at every call in global context.** 1.14 snapshots at the start of each top-level
  statement and at each `latestworld`. So `begin Core.eval(Main, :(ce(x::String) = 2)); ce("s") end`
  throws a `MethodError` in 1.14, but `@eval`, which lowering follows with a `latestworld`, works.
- **It doesn't narrow a redefined method's range.** Neither does 1.14: the old entry keeps
  `max_world = ∞`, and the newer one wins through its later `primary_world`.

## What 1.14 does

- **One global counter `W`** (`jl_world_counter`). A change is installed at `W+1`, and then `W`
  becomes `W+1`.
- **Each method entry** carries `min_world` (its birth, `primary_world`) and `max_world` (`∞`, or set
  by `delete_method`). A lookup in world `w` keeps the entries with `min ≤ w ≤ max`.
- **What bumps `W`:**
  - a method definition (a new function bumps twice: the binding, then the method);
  - a new or changed `const` (not one redeclared with an `egal` value);
  - a `global` declaration whose binding kind changes, including a new implicit global made by
    assignment;
  - `struct`, `abstract type` and imports;
  - `delete_method`.
- **Binding partitions.** Each binding is a chain of `[min, max] ↦ kind` (`const` with its value,
  `global`, declared, guard, imported, backdated const). Redefining a `const` closes the old
  partition and opens a new one, so code running in an older world keeps the old value.
  Redefining a struct with a different layout makes a new type, and old instances print as
  `@world(S, a:b)`.
- **The current world `cw`** is per task, and every change to it is scoped, so it is in effect per
  frame:
  - it is `W` at the start of each top-level statement, and after a `latestworld` in top-level code;
  - `Core.eval` and `invokelatest` run at `W`, and `invoke_in_world(w)` runs at `min(w, W)`; each
    restores `cw` after;
  - a new task inherits its creator's `cw`;
  - inside a call, `cw` never changes.
- **What reads `cw`:** generic dispatch, `Core.invoke`, global reads (`isdefinedglobal`,
  `setglobal!`), and the `world` field of `MethodError` and `UndefVarError`.

**Where JuliaLowering emits `latestworld`:**
- after every method definition;
- after every `const`, and after a `global` declaration (an assignment's implicit one included);
- twice in a `struct` (after the type, after the constructors);
- once in an `abstract type` or `primitive type`;
- after each import path;
- after a nested `toplevel`.

`include(…)`, `@eval` and hoisted closure types get `latestworld_if_toplevel`, which is dropped
outside top-level code. A call to `eval`, `Core.eval` or `include_string` gets none.

**What a conformance test can pin** (outputs as 1.14.0-rc1 prints them):
- **Defining and calling in one statement:** `begin f1() = 1; f1() end` gives `1`.
- **A method added by `@eval` inside a call, then called in that call:**
  ```
  ERROR: LoadError: MethodError: no method matching cm(::Float64)
  The applicable method may be too new: running in world age …, while current world is ….
  ```
  The candidate list then marks it `(method too new to be called from this world context.)`.
  The message names the worlds, so a test pins its shape, not its numbers. Rendered inside the
  same statement, the second line differs, so a test renders it from a later one.
- **Reading a global that `eval` made inside the same call:** `UndefVarError: …` with `The binding
  may be too new: running in world age …`.
- **A function binding made by `eval` and read from an older world** succeeds with a `WARNING:
  Detected access to binding … in a world prior to its definition world.` (a backdated const).
  Upstream says this will become an error.
- **The const-redefinition block** prints `1 2 2 3`. Its statements are:
  - `const c5 = 1`, then print;
  - `const c5 = 2`, then print;
  - `Core.declare_const(Main, :c5, 3)`, then print;
  - `Core.@latestworld`, then print.
- **`invokelatest` and `invoke_in_world`** see the latest world and the given one.

## M7's model

M7 follows 1.14: an explicit counter and ranges, not Juliette's snapshots. Deletion and binding
partitions need the ranges, and the messages print world numbers.

- **State:**
  - the counter `W`;
  - method entries `{signature, method, min, max = ∞}`;
  - binding partitions per name, `[min, max] ↦ kind and value`;
  - each frame's current world `cw`.
- **`latestworld`** sets `cw := W`, in top-level code only. That is its whole effect, and M5's
  lowered code, which defines nothing, needn't emit it. M7's lowering emits it where
  JuliaLowering does.
- **A top-level statement** starts with `cw := W`. A call keeps its caller's `cw`.
- **`invokelatest`** runs at `W`, and **`invoke_in_world(w)`** at `min(w, W)`. Both restore `cw`
  after.
- **Dispatch in world `w`:**
  - the candidates are the entries with `min ≤ w ≤ max` whose signature the argument types are
    under;
  - the unique most specific one is chosen, the later `min` winning between type-equal signatures;
  - no candidate, or no unique best, raises `MethodError` with `w`.
- **A global read in `w`** uses the partition that covers `w`. A guard raises `UndefVarError` with
  `w`.
- **A backdated const read from an older world:** jattle refuses it (#5), not warns. It is the
  case upstream says will become an error, and a refusal is never a wrong answer.
- **A dispatch cache** (#352) is keyed by world, or by a validity range, as `_gf_invoke_lookup`'s
  is.
- **Deferred:**
  - invalidation and backedges, which are a compiler's concern;
  - code-instance ranges;
  - precompile worlds;
  - opaque closures;
  - generated functions.
