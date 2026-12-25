# The Base inventory: how far Julia 1.14's `base/` gets through Verne

The issue is #1992, under M11 (#30). This page measures each of the 200 `.jl` files under `base/`
of the reference Julia, 1.14.0-rc1 (commit `31c5bbd047`): does it parse, which of its top-level
statements lower, and what stops the rest. It feeds the horizon goal of loading upstream Base, and
the feature order review (#2019). It is a measurement, not a plan: it ranks the gaps by how much of
Base each one stops, and names the issue that would lift each.

Measured on 2026-12-25 with Verne at `40a7b86f`. The numbers change as lowering grows; the
[commands below](#regenerating-the-tables) regenerate every table.

## Summary

- **Parse.** All 200 files parse with no error, through Verne's syntax driver (`validate` of the
  whole file). No parse bug to file.
- **Lower.** Of the 13,273 top-level statements, 3,332 (25%) lower with no refused part. The other
  9,941 stop in lowering. No file lowers in full; 37 files lower nothing, and 15 lower half or more.
  190 of the statements that lower are `include("…")` calls, which lower as calls but load nothing
  here.
- **Run.** Not measured: running Base is outside #1992's scope. Each file's statements do run in
  order inside the driver, so that later statements see the globals earlier ones define, but their
  results aren't checked. Since every file stops in lowering first, no file gets as far as running
  in full.
- **Where files stop.** A file's first stop is its first statement, in source order, that doesn't
  lower. Docstrings are the first stop of 74 files; `const`, `using`/`import` and modules are the
  first stop of 86 more.

### The ten gaps that stop the most files

A gap *stops* a file when some statement of the file needs it: the file can't load in full until
the gap is lifted. "Statements it stops first" counts the statements in which this gap is the first
one met in reading order. The full table is [below](#every-gap).

| # | Gap | Files it stops | Statements it stops | Statements it stops first | Files it stops first | Issue |
|---:|---|---:|---:|---:|---:|---|
| 1 | docstrings | 176 | 2079 | 2034 | 74 | #2076 |
| 2 | parametric types in a signature (`x::Vector{T}`) | 158 | 2192 | 616 | 6 | #2088 |
| 3 | type assertions and typed declarations (`x::T`) | 155 | 1381 | 260 | 0 | #2080 |
| 4 | unnamed parameters (`::Type{T}`) | 142 | 1903 | 1020 | 4 | #2078 |
| 5 | annotation macros (`@inline`, `@inbounds`, `@_*_meta`, …) | 140 | 1856 | 1191 | 4 | #2077 |
| 6 | calls through a module path (`Base.f(x)`) | 136 | 869 | 233 | 2 | #2081 |
| 7 | calls of a parametric type (`Vector{T}(…)`) | 135 | 873 | 128 | 0 | #2089 |
| 8 | `const` globals | 132 | 863 | 699 | 27 | #1867 |
| 9 | methods with `where` (static parameters) | 126 | 1836 | 1447 | 9 | #1519 |
| 10 | splatting in calls (`f(xs...)`) | 126 | 1044 | 215 | 2 | #2084 |

### The five gaps that free the most statements

Lifting gaps greedily, each step taking the gap that makes the most statements lower in full
(every gap they hold lifted):

| Step | Gap lifted | Statements it frees | Statements that lower, of 13,273 | Files that lower in full, of 200 |
|---:|---|---:|---:|---:|
| 1 | docstrings | 803 | 4,135 | 2 |
| 2 | annotation macros (`@inline`, `@inbounds`, `@_*_meta`, …) | 581 | 4,716 | 2 |
| 3 | unnamed parameters (`::Type{T}`) | 591 | 5,307 | 2 |
| 4 | parametric types in a signature (`x::Vector{T}`) | 649 | 5,956 | 2 |
| 5 | methods with `where` (static parameters) | 790 | 6,746 | 2 |

Five gaps take lowering from 25% to 51% of Base's statements, but whole files come much later:
only 8 files load in full after ten gaps, and 190 after all 41. Most files hold a long tail of rarer
forms.

## Every gap

Ordered by the files each stops. "Files it stops first" counts the files whose first stop is this
gap. "(survey)" marks a needs-survey issue, which files the tasks for its area. The issues numbered
from #2076 up were filed by this inventory.

| # | Gap | Files it stops | Statements it stops | Statements it stops first | Files it stops first | Issue |
|---:|---|---:|---:|---:|---:|---|
| 1 | docstrings | 176 | 2079 | 2034 | 74 | #2076 |
| 2 | parametric types in a signature (`x::Vector{T}`) | 158 | 2192 | 616 | 6 | #2088 |
| 3 | type assertions and typed declarations (`x::T`) | 155 | 1381 | 260 | 0 | #2080 |
| 4 | unnamed parameters (`::Type{T}`) | 142 | 1903 | 1020 | 4 | #2078 |
| 5 | annotation macros (`@inline`, `@inbounds`, `@_*_meta`, …) | 140 | 1856 | 1191 | 4 | #2077 |
| 6 | calls through a module path (`Base.f(x)`) | 136 | 869 | 233 | 2 | #2081 |
| 7 | calls of a parametric type (`Vector{T}(…)`) | 135 | 873 | 128 | 0 | #2089 |
| 8 | `const` globals | 132 | 863 | 699 | 27 | #1867 |
| 9 | methods with `where` (static parameters) | 126 | 1836 | 1447 | 9 | #1519 |
| 10 | splatting in calls (`f(xs...)`) | 126 | 1044 | 215 | 2 | #2084 |
| 11 | other macro calls | 126 | 720 | 196 | 0 | #1448 |
| 12 | indexed assignment (`a[i] = x`) | 103 | 447 | 51 | 1 | #2090 |
| 13 | keyword methods | 91 | 553 | 258 | 0 | #1851 |
| 14 | calls of a computed callee (`typeof(x)(…)`) | 89 | 290 | 44 | 0 | #2086 |
| 15 | closures that capture variables | 83 | 279 | 22 | 0 | #1658 |
| 16 | `using`, `import`, `export`, `public` | 83 | 249 | 197 | 27 | #1998 (survey) |
| 17 | foreign calls (`ccall`, `@ccall`, `cglobal`, `llvmcall`) | 81 | 688 | 247 | 2 | #2083 |
| 18 | quoted code (`:(…)`, `quote`) | 81 | 292 | 41 | 0 | #1447 |
| 19 | parametric types (`struct S{T}`, `abstract type A{T}`) | 73 | 218 | 71 | 4 | #1702 |
| 20 | inner constructors | 70 | 173 | 77 | 3 | #1700 |
| 21 | comprehensions and generators | 61 | 163 | 22 | 0 | #1996 (survey) |
| 22 | macro definitions | 55 | 198 | 79 | 0 | #1448 |
| 23 | methods of another module's function (`Base.f(x) = …`) | 54 | 316 | 207 | 2 | #2082 |
| 24 | `try` | 51 | 240 | 68 | 0 | #2091 |
| 25 | constructors with parameters (`T{S}(x) = …`) | 51 | 201 | 16 | 0 | #1237 |
| 26 | modules | 51 | 57 | 43 | 32 | #1998 (survey) |
| 27 | `do` blocks | 49 | 146 | 34 | 0 | #1660 |
| 28 | computed types in a signature (`x::typeof(f)`) | 48 | 193 | 22 | 0 | #2088 |
| 29 | `@eval` (code generation) | 48 | 163 | 134 | 0 | #1447 |
| 30 | array literals | 46 | 103 | 22 | 0 | #1996 (survey) |
| 31 | qualified types in a signature (`x::Base.T`) | 35 | 123 | 71 | 0 | #2081 |
| 32 | string macros (`r"…"`, `big"…"`, …) | 34 | 132 | 9 | 0 | #1448 |
| 33 | callable objects (`(f::F)(x) = …`) | 29 | 102 | 38 | 1 | #2086 |
| 34 | other method names | 29 | 84 | 0 | 0 | #1447 |
| 35 | return types (`f(x)::T`) | 25 | 107 | 75 | 0 | #2085 |
| 36 | broadcast calls and assignments (`f.(x)`, `x .= y`) | 25 | 61 | 6 | 0 | #2093 |
| 37 | named tuples | 19 | 63 | 3 | 0 | #2044 |
| 38 | destructuring parameters (`f((a, b)) = …`) | 11 | 26 | 6 | 0 | #2079 |
| 39 | unclassified | 10 | 10 | 10 | 0 | — |
| 40 | `Float32` and `Float16` literals | 8 | 82 | 8 | 0 | #1523 |
| 41 | `@generated` functions | 7 | 22 | 11 | 0 | #2092 |
| 42 | `primitive type` | 4 | 15 | 10 | 0 | #1445 |

Notes on some rows:

- **Foreign calls.** `ccall(…)` lowers today, but as a call of a global named `ccall` (#2083), not
  as Julia's `foreigncall`. Such statements count as stopped: 186 of them would lower otherwise.
- **Calls through a module path.** Reading `Sys.ARCH` lowers (to `Base.getproperty`); calling
  `Base.f(x)` doesn't. Only calls count.
- **Other method names** are names written by interpolation inside `@eval` (`$f(x) = …`). The gap
  never stops a statement first: `@eval` always comes before it.
- **Unclassified.** 10 statements are refused but hold no form a detector names:
  `abstract type AbstractTerminal <: Base.AbstractPipe` (a supertype through a module path); two
  methods with a `Union{…}...` vararg parameter (`reshapedarray.jl:115`, `multidimensional.jl:89`);
  two bodies with `>:` (`missing.jl:41`, `some.jl:27`); and five whose refused part this method
  doesn't find (`asyncmap.jl:325`, `binaryplatforms.jl:222`, `bitarray.jl:1878`, `gmp.jl:159`,
  `pair.jl:44`).

### The greedy order in full

| Step | Gap lifted | Statements it frees | Statements that lower, of 13,273 | Files that lower in full, of 200 |
|---:|---|---:|---:|---:|
| 1 | docstrings | 803 | 4,135 | 2 |
| 2 | annotation macros (`@inline`, `@inbounds`, `@_*_meta`, …) | 581 | 4,716 | 2 |
| 3 | unnamed parameters (`::Type{T}`) | 591 | 5,307 | 2 |
| 4 | parametric types in a signature (`x::Vector{T}`) | 649 | 5,956 | 2 |
| 5 | methods with `where` (static parameters) | 790 | 6,746 | 2 |
| 6 | `const` globals | 565 | 7,311 | 4 |
| 7 | splatting in calls (`f(xs...)`) | 518 | 7,829 | 5 |
| 8 | type assertions and typed declarations (`x::T`) | 494 | 8,323 | 5 |
| 9 | calls of a parametric type (`Vector{T}(…)`) | 383 | 8,706 | 5 |
| 10 | foreign calls (`ccall`, `@ccall`, `cglobal`, `llvmcall`) | 406 | 9,112 | 8 |
| 11 | calls through a module path (`Base.f(x)`) | 382 | 9,494 | 9 |
| 12 | keyword methods | 352 | 9,846 | 11 |
| 13 | other macro calls | 361 | 10,207 | 13 |
| 14 | indexed assignment (`a[i] = x`) | 263 | 10,470 | 18 |
| 15 | methods of another module's function (`Base.f(x) = …`) | 228 | 10,698 | 18 |
| 16 | `using`, `import`, `export`, `public` | 200 | 10,898 | 21 |
| 17 | `try` | 167 | 11,065 | 21 |
| 18 | computed types in a signature (`x::typeof(f)`) | 145 | 11,210 | 21 |
| 19 | parametric types (`struct S{T}`, `abstract type A{T}`) | 142 | 11,352 | 21 |
| 20 | constructors with parameters (`T{S}(x) = …`) | 140 | 11,492 | 23 |
| 21 | inner constructors | 149 | 11,641 | 27 |
| 22 | calls of a computed callee (`typeof(x)(…)`) | 133 | 11,774 | 34 |
| 23 | closures that capture variables | 121 | 11,895 | 40 |
| 24 | string macros (`r"…"`, `big"…"`, …) | 113 | 12,008 | 41 |
| 25 | `do` blocks | 111 | 12,119 | 42 |
| 26 | macro definitions | 110 | 12,229 | 44 |
| 27 | qualified types in a signature (`x::Base.T`) | 109 | 12,338 | 46 |
| 28 | comprehensions and generators | 105 | 12,443 | 54 |
| 29 | return types (`f(x)::T`) | 103 | 12,546 | 61 |
| 30 | quoted code (`:(…)`, `quote`) | 100 | 12,646 | 68 |
| 31 | callable objects (`(f::F)(x) = …`) | 88 | 12,734 | 74 |
| 32 | `Float32` and `Float16` literals | 79 | 12,813 | 78 |
| 33 | array literals | 78 | 12,891 | 90 |
| 34 | `@eval` (code generation) | 77 | 12,968 | 99 |
| 35 | other method names | 71 | 13,039 | 111 |
| 36 | named tuples | 55 | 13,094 | 118 |
| 37 | broadcast calls and assignments (`f.(x)`, `x .= y`) | 54 | 13,148 | 129 |
| 38 | modules | 52 | 13,200 | 170 |
| 39 | destructuring parameters (`f((a, b)) = …`) | 26 | 13,226 | 180 |
| 40 | `@generated` functions | 22 | 13,248 | 186 |
| 41 | `primitive type` | 15 | 13,263 | 190 |

## How it was measured

Lowering doesn't say why it refuses. It replaces each form it doesn't support with an
`unreachable` statement, with no reason attached (`linearize.rt`'s `unsupported`, and desugar's
`bad`). So the measurement has two halves:

1. **What lowers.** Each file is split into its top-level statements, descending into `module`
   bodies, by Julia's own `JuliaSyntax` (`split.jl`). Each statement is sent, in source order,
   through one session of Verne's lower driver per file (`ir`, which lowers a statement with the
   globals defined so far and then runs it). A statement *lowers* when neither its top-level code
   nor any method body it defines holds an `unreachable`. No statement gave a lowering error, an
   empty result or a timeout.
2. **Why the rest stop.** Each statement's syntax is scanned for forms that probes of the driver
   showed are refused. `split.jl` lists the forms in reading order, and `analyze.py` maps each to
   its gap. A stopped statement's gaps are the gaps of its forms; its *first* gap is the first one
   met. The detectors were refined until every refused statement but 10 has one. As a check from
   the other side, no detector fires on a statement that lowers, except `ccall` (counted on
   purpose, above) and three statements.

What this method doesn't see:

- A statement can hold a refused form that no detector names, besides a named one. Then the greedy
  order frees it too early. The 10 unclassified statements bound how often the detectors miss
  entirely, not how often they miss a second gap.
- Some forms are refused only in some contexts. The detectors follow the probes, which test each
  form in the simplest context.
- A module statement counts once, as stopped by "modules". Its body's statements are measured as
  statements of their own.
- A file that lowers in full may still fail to run. This page doesn't measure running.

A possible follow-up would make this exact: lowering could attach its reason to each
`unreachable`. Then the gaps would be read from lowering itself, not inferred from the syntax.

## Every file

"Lower" counts the statements that lower. "First stop" is the line of the first statement that
doesn't, and "its gap" is that statement's first gap.

| File | Statements | Lower | First stop (line) | Its gap |
|---|---:|---:|---:|---|
| `Base.jl` | 180 | 119 | 3 | `const` globals |
| `Base_compiler.jl` | 144 | 73 | 3 | modules |
| `Enums.jl` | 23 | 1 | 3 | modules |
| `Terminals.jl` | 65 | 37 | 3 | modules |
| `abstractarray.jl` | 492 | 123 | 5 | docstrings |
| `abstractarraymath.jl` | 55 | 18 | 7 | parametric types in a signature (`x::Vector{T}`) |
| `abstractdict.jl` | 78 | 28 | 5 | docstrings |
| `abstractset.jl` | 75 | 35 | 3 | methods with `where` (static parameters) |
| `accumulate.jl` | 27 | 5 | 7 | methods with `where` (static parameters) |
| `anyall.jl` | 14 | 0 | 5 | docstrings |
| `array.jl` | 277 | 39 | 5 | docstrings |
| `arraymath.jl` | 23 | 6 | 12 | methods with `where` (static parameters) |
| `arrayshow.jl` | 35 | 9 | 36 | docstrings |
| `asyncevent.jl` | 27 | 4 | 5 | docstrings |
| `asyncmap.jl` | 28 | 9 | 3 | `using`, `import`, `export`, `public` |
| `atomics.jl` | 41 | 4 | 3 | `using`, `import`, `export`, `public` |
| `baseext.jl` | 18 | 0 | 5 | docstrings |
| `binaryplatforms.jl` | 88 | 13 | 3 | modules |
| `bitarray.jl` | 194 | 53 | 7 | docstrings |
| `bitset.jl` | 58 | 27 | 3 | `const` globals |
| `bool.jl` | 42 | 33 | 3 | `using`, `import`, `export`, `public` |
| `boot.jl` | 389 | 176 | 217 | `using`, `import`, `export`, `public` |
| `broadcast.jl` | 1 | 0 | 3 | docstrings |
| `c.jl` | 27 | 1 | 5 | docstrings |
| `cartesian.jl` | 35 | 10 | 3 | modules |
| `channels.jl` | 45 | 12 | 3 | docstrings |
| `char.jl` | 77 | 25 | 3 | `using`, `import`, `export`, `public` |
| `checked.jl` | 1 | 0 | 5 | docstrings |
| `client.jl` | 74 | 26 | 8 | `const` globals |
| `cmd.jl` | 96 | 38 | 6 | `const` globals |
| `cmem.jl` | 4 | 0 | 3 | docstrings |
| `combinatorics.jl` | 31 | 10 | 5 | `const` globals |
| `complex.jl` | 169 | 74 | 3 | docstrings |
| `condition.jl` | 36 | 18 | 5 | annotation macros (`@inline`, `@inbounds`, `@_*_meta`, …) |
| `coreio.jl` | 23 | 10 | 11 | splatting in calls (`f(xs...)`) |
| `coreir.jl` | 10 | 1 | 3 | methods of another module's function (`Base.f(x) = …`) |
| `cpuid.jl` | 25 | 4 | 3 | modules |
| `ctypes.jl` | 14 | 0 | 6 | docstrings |
| `deepcopy.jl` | 14 | 1 | 8 | docstrings |
| `deprecated.jl` | 76 | 6 | 22 | `const` globals |
| `dict.jl` | 109 | 21 | 3 | methods with `where` (static parameters) |
| `div.jl` | 52 | 7 | 5 | docstrings |
| `docs/Docs.jl` | 1 | 0 | 3 | docstrings |
| `docs/basedocs.jl` | 198 | 1 | 4 | modules |
| `docs/bindings.jl` | 14 | 10 | 3 | inner constructors |
| `docs/core.jl` | 10 | 5 | 3 | modules |
| `docs/intrinsicsdocs.jl` | 29 | 0 | 3 | docstrings |
| `docs/utils.jl` | 18 | 2 | 5 | `using`, `import`, `export`, `public` |
| `download.jl` | 4 | 3 | 8 | docstrings |
| `env.jl` | 23 | 1 | 3 | calls through a module path (`Base.f(x)`) |
| `error.jl` | 27 | 3 | 19 | docstrings |
| `errorshow.jl` | 111 | 26 | 3 | docstrings |
| `essentials.jl` | 156 | 30 | 3 | `using`, `import`, `export`, `public` |
| `experimental.jl` | 1 | 0 | 3 | docstrings |
| `exports.jl` | 2 | 0 | 4 | `using`, `import`, `export`, `public` |
| `expr.jl` | 93 | 15 | 3 | annotation macros (`@inline`, `@inbounds`, `@_*_meta`, …) |
| `fastmath.jl` | 64 | 13 | 26 | modules |
| `file.jl` | 113 | 18 | 5 | `using`, `import`, `export`, `public` |
| `filesystem.jl` | 81 | 13 | 7 | docstrings |
| `flfrontend.jl` | 4 | 1 | 5 | parametric types in a signature (`x::Vector{T}`) |
| `float.jl` | 185 | 31 | 3 | `const` globals |
| `floatfuncs.jl` | 66 | 32 | 19 | docstrings |
| `gcutils.jl` | 9 | 3 | 4 | docstrings |
| `generator.jl` | 34 | 14 | 3 | docstrings |
| `genericmemory.jl` | 53 | 7 | 5 | docstrings |
| `gmp.jl` | 241 | 84 | 3 | modules |
| `hamt.jl` | 39 | 8 | 1 | modules |
| `hashing.jl` | 56 | 28 | 3 | `const` globals |
| `iddict.jl` | 27 | 5 | 3 | docstrings |
| `idset.jl` | 21 | 5 | 3 | docstrings |
| `indices.jl` | 116 | 42 | 3 | docstrings |
| `initdefs.jl` | 53 | 12 | 5 | docstrings |
| `int.jl` | 199 | 54 | 10 | `const` globals |
| `intfuncs.jl` | 116 | 30 | 5 | docstrings |
| `io.jl` | 155 | 33 | 5 | docstrings |
| `iobuffer.jl` | 78 | 34 | 33 | parametric types (`struct S{T}`, `abstract type A{T}`) |
| `iostream.jl` | 49 | 6 | 5 | `const` globals |
| `irrationals.jl` | 83 | 31 | 5 | docstrings |
| `iterators.jl` | 1 | 0 | 3 | docstrings |
| `libc.jl` | 71 | 14 | 3 | modules |
| `libdl.jl` | 53 | 3 | 3 | modules |
| `libuv.jl` | 47 | 18 | 8 | foreign calls (`ccall`, `@ccall`, `cglobal`, `llvmcall`) |
| `linked_list.jl` | 22 | 6 | 3 | parametric types (`struct S{T}`, `abstract type A{T}`) |
| `linking.jl` | 38 | 7 | 2 | modules |
| `loading.jl` | 355 | 79 | 4 | `const` globals |
| `loading_cache.jl` | 18 | 5 | 9 | `const` globals |
| `lock.jl` | 63 | 6 | 3 | `const` globals |
| `locks-mt.jl` | 12 | 0 | 3 | `using`, `import`, `export`, `public` |
| `logging/ConsoleLogger.jl` | 12 | 3 | 3 | docstrings |
| `logging/logging.jl` | 80 | 18 | 3 | modules |
| `math.jl` | 117 | 23 | 3 | modules |
| `mathconstants.jl` | 1 | 0 | 3 | docstrings |
| `meta.jl` | 1 | 0 | 3 | docstrings |
| `methodshow.jl` | 32 | 7 | 5 | `const` globals |
| `missing.jl` | 91 | 16 | 7 | docstrings |
| `module.jl` | 7 | 4 | 16 | indexed assignment (`a[i] = x`) |
| `mpfr.jl` | 249 | 61 | 3 | modules |
| `multidimensional.jl` | 329 | 50 | 4 | modules |
| `multimedia.jl` | 51 | 12 | 3 | modules |
| `multinverses.jl` | 24 | 2 | 3 | modules |
| `namedtuple.jl` | 85 | 18 | 3 | `using`, `import`, `export`, `public` |
| `ntuple.jl` | 7 | 0 | 5 | docstrings |
| `number.jl` | 63 | 28 | 6 | methods with `where` (static parameters) |
| `opaque_closure.jl` | 5 | 0 | 3 | docstrings |
| `operators.jl` | 146 | 42 | 5 | docstrings |
| `optimized_generics.jl` | 3 | 0 | 3 | modules |
| `options.jl` | 11 | 2 | 4 | parametric types in a signature (`x::Vector{T}`) |
| `ordering.jl` | 37 | 11 | 3 | modules |
| `osinfo.jl` | 14 | 0 | 4 | `using`, `import`, `export`, `public` |
| `osutils.jl` | 1 | 0 | 3 | docstrings |
| `pair.jl` | 20 | 11 | 3 | `const` globals |
| `parse.jl` | 33 | 1 | 5 | docstrings |
| `parsers/Parsers.jl` | 1 | 0 | 3 | docstrings |
| `parsers/floats.jl` | 36 | 1 | 15 | parametric types in a signature (`x::Vector{T}`) |
| `parsers/ints.jl` | 16 | 0 | 10 | annotation macros (`@inline`, `@inbounds`, `@_*_meta`, …) |
| `partr.jl` | 18 | 0 | 3 | modules |
| `path.jl` | 40 | 3 | 5 | `using`, `import`, `export`, `public` |
| `pcre.jl` | 38 | 6 | 5 | modules |
| `permuteddimsarray.jl` | 35 | 1 | 3 | modules |
| `pkgid.jl` | 8 | 4 | 3 | inner constructors |
| `pointer.jl` | 50 | 13 | 3 | docstrings |
| `precompilation.jl` | 144 | 30 | 1 | modules |
| `process.jl` | 93 | 28 | 3 | inner constructors |
| `promotion.jl` | 94 | 12 | 5 | docstrings |
| `public.jl` | 1 | 0 | 3 | `using`, `import`, `export`, `public` |
| `range.jl` | 278 | 104 | 3 | splatting in calls (`f(xs...)`) |
| `rational.jl` | 134 | 50 | 3 | docstrings |
| `rawbigfloats.jl` | 22 | 3 | 5 | unnamed parameters (`::Type{T}`) |
| `reduce.jl` | 137 | 21 | 8 | `const` globals |
| `reducedim.jl` | 103 | 20 | 6 | methods with `where` (static parameters) |
| `reflection.jl` | 60 | 0 | 3 | docstrings |
| `refpointer.jl` | 38 | 8 | 3 | `using`, `import`, `export`, `public` |
| `refvalue.jl` | 7 | 2 | 5 | parametric types (`struct S{T}`, `abstract type A{T}`) |
| `regex.jl` | 81 | 30 | 7 | `const` globals |
| `reinterpretarray.jl` | 110 | 13 | 3 | docstrings |
| `reshapedarray.jl` | 125 | 31 | 3 | `using`, `import`, `export`, `public` |
| `rounding.jl` | 74 | 7 | 3 | modules |
| `runtime_internals.jl` | 232 | 42 | 5 | docstrings |
| `ryu/Ryu.jl` | 19 | 4 | 1 | modules |
| `ryu/exp.jl` | 1 | 0 | 1 | methods with `where` (static parameters) |
| `ryu/fixed.jl` | 1 | 0 | 1 | methods with `where` (static parameters) |
| `ryu/shortest.jl` | 2 | 0 | 1 | docstrings |
| `ryu/utils.jl` | 47 | 6 | 1 | `const` globals |
| `scopedvalues.jl` | 30 | 5 | 3 | modules |
| `secretbuffer.jl` | 30 | 15 | 3 | docstrings |
| `set.jl` | 101 | 28 | 3 | docstrings |
| `shell.jl` | 17 | 3 | 5 | `const` globals |
| `show.jl` | 299 | 110 | 3 | `using`, `import`, `export`, `public` |
| `simdloop.jl` | 13 | 6 | 5 | modules |
| `slicearray.jl` | 23 | 7 | 1 | docstrings |
| `some.jl` | 24 | 7 | 3 | docstrings |
| `sort.jl` | 182 | 36 | 3 | modules |
| `special/cbrt.jl` | 6 | 1 | 17 | docstrings |
| `special/exp.jl` | 80 | 1 | 6 | unnamed parameters (`::Type{T}`) |
| `special/hyperbolic.jl` | 35 | 5 | 20 | unnamed parameters (`::Type{T}`) |
| `special/log.jl` | 30 | 1 | 11 | `using`, `import`, `export`, `public` |
| `special/pow.jl` | 11 | 0 | 1 | annotation macros (`@inline`, `@inbounds`, `@_*_meta`, …) |
| `special/rem2pi.jl` | 16 | 4 | 2 | `const` globals |
| `special/rem_pio2.jl` | 7 | 0 | 27 | `const` globals |
| `special/trig.jl` | 173 | 41 | 28 | methods with `where` (static parameters) |
| `stacktraces.jl` | 1 | 0 | 3 | docstrings |
| `stat.jl` | 51 | 6 | 5 | `using`, `import`, `export`, `public` |
| `stream.jl` | 148 | 45 | 3 | `using`, `import`, `export`, `public` |
| `strings/annotated.jl` | 81 | 20 | 3 | `const` globals |
| `strings/annotated_io.jl` | 58 | 13 | 5 | parametric types in a signature (`x::Vector{T}`) |
| `strings/basic.jl` | 92 | 21 | 3 | `using`, `import`, `export`, `public` |
| `strings/cstring.jl` | 46 | 8 | 3 | `using`, `import`, `export`, `public` |
| `strings/io.jl` | 43 | 14 | 5 | docstrings |
| `strings/lazy.jl` | 14 | 11 | 1 | docstrings |
| `strings/search.jl` | 62 | 11 | 3 | docstrings |
| `strings/string.jl` | 71 | 9 | 3 | docstrings |
| `strings/strings.jl` | 8 | 6 | 7 | `using`, `import`, `export`, `public` |
| `strings/stringview.jl` | 47 | 12 | 1 | `const` globals |
| `strings/substring.jl` | 54 | 6 | 3 | docstrings |
| `strings/unicode.jl` | 122 | 14 | 4 | modules |
| `strings/util.jl` | 105 | 19 | 3 | docstrings |
| `subarray.jl` | 158 | 24 | 3 | parametric types (`struct S{T}`, `abstract type A{T}`) |
| `summarysize.jl` | 16 | 0 | 3 | parametric types in a signature (`x::Vector{T}`) |
| `syntax.jl` | 91 | 30 | 3 | `const` globals |
| `sysimg.jl` | 10 | 0 | 3 | calls through a module path (`Base.f(x)`) |
| `sysinfo.jl` | 47 | 3 | 5 | docstrings |
| `task.jl` | 93 | 21 | 5 | methods of another module's function (`Base.f(x) = …`) |
| `terminfo.jl` | 28 | 7 | 8 | docstrings |
| `terminfo_data.jl` | 6 | 0 | 13 | docstrings |
| `threadcall.jl` | 6 | 0 | 3 | `const` globals |
| `threadingconstructs.jl` | 42 | 8 | 3 | `using`, `import`, `export`, `public` |
| `threads.jl` | 1 | 0 | 3 | docstrings |
| `threads_overloads.jl` | 3 | 0 | 3 | docstrings |
| `timing.jl` | 44 | 9 | 82 | foreign calls (`ccall`, `@ccall`, `cglobal`, `llvmcall`) |
| `toml/parser.jl` | 96 | 20 | 3 | `using`, `import`, `export`, `public` |
| `toml/printer.jl` | 35 | 4 | 3 | `using`, `import`, `export`, `public` |
| `toml/toml.jl` | 1 | 0 | 3 | docstrings |
| `traits.jl` | 27 | 12 | 10 | unnamed parameters (`::Type{T}`) |
| `tuple.jl` | 153 | 45 | 3 | `using`, `import`, `export`, `public` |
| `twiceprecision.jl` | 115 | 24 | 9 | docstrings |
| `util.jl` | 45 | 3 | 5 | `const` globals |
| `uuid.jl` | 20 | 7 | 3 | docstrings |
| `version.jl` | 102 | 46 | 5 | `const` globals |
| `views.jl` | 11 | 1 | 3 | docstrings |
| `weakdict.jl` | 78 | 21 | 10 | callable objects (`(f::F)(x) = …`) |

## Regenerating the tables

The scripts are not committed as tools (#1992's scope). They are reproduced below. Save the three
of them in a directory `$D`, then run, from the repository's root:

```sh
D=/path/to/inventory          # holds split.jl, measure.py and analyze.py
REF=31c5bbd047                # Julia 1.14.0-rc1, in a checkout of JuliaLang/julia at ~/git/julia
git -C ~/git/julia archive $REF base | tar -x -C $D
bazel build //crates/verne/lower/driver:lower_driver_unproved \
  //crates/verne/syntax/driver:syntax_driver_unproved
cp bazel-bin/crates/verne/lower/driver/lower_driver_unproved \
  bazel-bin/crates/verne/syntax/driver/syntax_driver_unproved $D/
# the statements and their forms, under Julia 1.14 and the memory gate
tools/shell/probe.sh --mem 2G tools/shell/julia_probe.sh $D/split.jl $D/base > $D/stmts.tsv
# lower each statement (about 10 minutes)
python3 $D/measure.py $D $PWD/tools/shell/probe.sh
# every table on this page
python3 $D/analyze.py $D
```

`analyze.py` prints the summary counts, the gap table, the greedy order, the file table, the
unclassified statements, the detector check and the shortest examples of each gap. To fill the
issue column, put the gap table's gap and issue columns in `$D/gap_issues.tsv`, a tab between
them.

`split.jl`'s list of module names is the module tree of Julia 1.14's Base, `Core` included. A call
through any other dotted name counts as a call of a computed callee.

<details><summary><code>split.jl</code>: the statements and their forms</summary>

```julia
# Split each base/ file into top-level statements (descending into `module` bodies), with the byte
# range of each and the syntactic features it holds, in pre-order. Output: one TSV line a statement:
# file, module path, index, line, first byte (0-based), byte count, features (space-separated).
using Base.JuliaSyntax: JuliaSyntax, SyntaxNode, parseall, children, kind, byte_range, @K_str

const ROOT = ARGS[1]

name_of(x) = x isa Symbol ? String(x) : x isa GlobalRef ? String(x.name) :
             x isa Expr && x.head == :. ? name_of(x.args[end]) : x isa QuoteNode ? name_of(x.value) : string(x)

const SCOPES = Vector{Set{Symbol}}()

syms!(acc, x) = (x isa Symbol ? push!(acc, x) : x isa Expr && x.head != :quote && foreach(a -> syms!(acc, a), x.args); acc)
function locals_of(def)
    acc = Set{Symbol}()
    s = def.args[1]
    while s isa Expr && s.head in (:where, :(::)) && s.head != :call; s = s.args[1]; end
    s isa Expr && s.head == :call && foreach(p -> syms!(acc, p isa Expr && p.head == :(::) ? p.args[1] : p), s.args[2:end])
    assigned!(acc, def.args[end])
    acc
end
assigned!(acc, x) = x isa Expr && (x.head == :(=) && length(x.args) == 2 ? (syms!(acc, x.args[1] isa Expr && x.args[1].head == :(::) ? x.args[1].args[1] : x.args[1]); assigned!(acc, x.args[2])) :
    x.head in (:->, :function) ? nothing : foreach(a -> assigned!(acc, a), x.args))

const MODULES = Set{Symbol}(Symbol.(["Core","AnnotatedDisplay","Artifacts","Base","BaseDocs","BinaryPlatforms","BLAS","BlasFlag","Broadcast","Cartesian","Checked","Compiler","CompilerPlugins","CompilerSupportLibraries_jll","CoreDocs","CoreLogging","CPUID","Docs","DSFMT","Enums","EscapeAnalysis","Experimental","FakePTYs","FastMath","Filesystem","FileWatching","GC","GMP","HashArrayMappedTries","IRShow","Iterators","IteratorsMD","JuliaLowering","JuliaSyntax","KeyValue","LAPACK","libblastrampoline_jll","Libc","Libdl","LinearAlgebra","Linking","Main","Math","MathConstants","Meta","MPFR","MPQ","MPZ","Multimedia","MultiplicativeInverses","OpenBLAS_jll","Order","Parsers","Partr","PCRE","PermutedDimsArrays","Pidfile","Precompilation","__precompile_script","Printer","Random","ReinferUtils","_RepeatInnerOuter","Rounding","Ryu","ScopedValues","SHA","SimdLoop","Sockets","Sort","StackTraces","Sys","Terminals","Threads","Timings","Tokenize","TOML","TrimVerifier","Unicode","XoshiroSimd"]))

const OK_LIT = (Int64, Float64, Bool, Char, String, Symbol, Nothing, UInt8, LineNumberNode)

function walk(x, out)
    if x isa QuoteNode
        return
    elseif !(x isa Expr)
        x isa Union{Number,AbstractChar} && !(typeof(x) in OK_LIT) && push!(out, "lit:$(typeof(x))")
        return
    end
    h = x.head
    if h == :macrocall
        push!(out, "macro:" * name_of(x.args[1]))
        n = name_of(x.args[1])
        (endswith(n, "_str") || endswith(n, "_cmd")) && return
        foreach(a -> walk(a, out), x.args[2:end])
        return
    end
    if (h == :function || h == :(=)) && length(x.args) >= 1 && is_sig(x.args[1])
        push!(out, "def")
        sig(x.args[1], out)
        push!(SCOPES, locals_of(x))
        try
            foreach(a -> walk(a, out), x.args[2:end])
        finally
            pop!(SCOPES)
        end
        return
    end
    if (h == :-> || (h == :function && length(x.args) == 2)) && !isempty(SCOPES)
        own = syms!(Set{Symbol}(), x.args[1])
        free = setdiff(syms!(Set{Symbol}(), x.args[2]), own)
        any(sc -> !isempty(intersect(sc, free)), SCOPES) && push!(out, "closure:capture")
    end
    if h == :(=) && x.args[1] isa Expr && x.args[1].head == :ref
        push!(out, "assign:index")
    end
    if h in (Symbol("+="), Symbol("-="), Symbol("*="), Symbol("|="), Symbol("&="), Symbol("<<="), Symbol(">>="), Symbol("/="), Symbol("^="), Symbol("%="), Symbol("⊻=")) && x.args[1] isa Expr && x.args[1].head == :ref
        push!(out, "assign:index")
    end
    if h == :call && x.args[1] isa Expr
        c = x.args[1]
        if c.head == :curly
            push!(out, "call:curly")
        elseif c.head == :. && length(c.args) == 2 && c.args[2] isa QuoteNode
            push!(out, c.args[1] isa Symbol && c.args[1] in MODULES ? "dot:path" : "call:computed")
        elseif c.head != :.
            push!(out, "call:computed")
        end
    end
    h == :(=) && x.args[1] isa Expr && x.args[1].head == :curly && push!(out, "alias:param")
    if h == :(=) && x.args[1] isa Expr && x.args[1].head == :(::)
        push!(out, "assign:typed")
    end
    if h == :local || h == :global
        any(a -> a isa Expr && (a.head == :(::) || (a.head == :(=) && a.args[1] isa Expr && a.args[1].head == :(::))), x.args) && push!(out, "decl:typed")
    end
    if h == :struct
        n = x.args[2]
        n isa Expr && n.head == :(<:) && (n = n.args[1])
        n isa Expr && n.head == :curly && push!(out, "struct:param")
        any(a -> a isa Expr && (a.head == :function || (a.head == :(=) && is_sig(a.args[1]))), x.args[3].args) && push!(out, "struct:inner")
        any(a -> a isa Expr && a.head == :macrocall, x.args[3].args) && push!(out, "struct:macro")
        for a in x.args[3].args
            a isa Expr && a.head == :(::) && length(a.args) == 2 && ptype(a, out, "field")
        end
        push!(out, "head:struct")
        foreach(a -> a isa Expr && a.head != :(::) && walk(a, out), x.args[3].args)
        return
    end
    if h == :abstract
        n = x.args[1]
        n isa Expr && n.head == :(<:) && (n = n.args[1])
        n isa Expr && n.head == :curly && push!(out, "abstract:param")
    end
    if h == :call && length(x.args) >= 1
        f = name_of(x.args[1])
        f in ("ccall", "cglobal", "llvmcall") && push!(out, "call:$f")
    end
    if h == :. && length(x.args) == 2
        a, b = x.args
        if b isa QuoteNode
            nothing  # a read, `Base.x`, lowers to Base.getproperty
        elseif b isa Expr && b.head == :tuple
            push!(out, "dot:call")
        end
    end
    h == :tuple && any(a -> a isa Expr && (a.head == :(=) || a.head == :parameters), x.args) && push!(out, "head:named_tuple")
    push!(out, "head:$h")
    foreach(a -> walk(a, out), x.args)
end

function is_sig(s)
    s isa Expr || return false
    s.head == :where && return is_sig(s.args[1])
    s.head == :(::) && length(s.args) == 2 && return is_sig(s.args[1])
    s.head == :call
end

function sig(s, out)
    while s.head == :where
        push!(out, "sig:where")
        s = s.args[1]
    end
    if s.head == :(::)
        push!(out, "sig:rettype")
        s = s.args[1]
    end
    f = s.args[1]
    if f isa Expr
        f.head == :. ? push!(out, "sig:dotted") : f.head == :(::) ? push!(out, "sig:callable") :
        f.head == :curly ? push!(out, "sig:curly") : push!(out, "sig:other")
    end
    for p in s.args[2:end]
        p isa Expr || continue
        if p.head == :parameters
            push!(out, "sig:kw"); foreach(a -> walk(a, out), p.args)
        elseif p.head == :kw
            push!(out, "sig:default"); walk(p.args[2], out); ptype(p.args[1], out)
        else
            ptype(p, out)
        end
    end
end

# A curly a signature takes: `Type`, `Union` or `Tuple` over names and such curlies.
plain(t) = t isa Symbol || (t isa Expr && t.head == :curly && name_of(t.args[1]) in ("Type", "Union", "Tuple") && all(plain, t.args[2:end]))

function ptype(p, out, pre = "sig")
    p isa Expr || return
    p.head == :... && return ptype(p.args[1], out, pre)
    p.head == :kw && return ptype(p.args[1], out, pre)
    if p.head == :macrocall
        push!(out, "macro:" * String(name_of(p.args[1])))
        return ptype(p.args[end], out, pre)
    end
    p.head == :(::) || (push!(out, "sig:pattern"); return)
    length(p.args) == 1 && push!(out, "sig:anon")
    t = p.args[end]
    t isa Expr || return
    if t.head == :curly
        plain(t) || push!(out, pre * ":ptype-curly")
    elseif t.head == :.
        push!(out, pre * ":ptype-dot")
    elseif t.head == :where
        push!(out, pre * ":ptype-where")
    else
        push!(out, pre * ":ptype-other")
    end
end

uniq(v) = (s = Set{String}(); [x for x in v if !(x in s) && (push!(s, x); true)])

function emit(io, file, mod, i, text, node)
    r = byte_range(node)
    line = count(==(UInt8('\n')), codeunits(text)[1:first(r)-1]) + 1
    feats = String[]
    kind(node) in (K"module",) && push!(feats, "head:module")
    try
        walk(Expr(node), feats)
    catch e
        push!(feats, "julia-expr-error")
    end
    println(io, join((file, mod, i, line, first(r) - 1, length(r), join(uniq(feats), " ")), '\t'))
end

function stmts(io, file, mod, text, parent, counter)
    for c in children(parent)
        counter[] += 1
        if kind(c) == K"module"
            emit(io, file, mod, counter[], text, c)
            kids = children(c)
            name = string(Expr(kids[end-1]))
            stmts(io, file, mod == "" ? name : mod * "." * name, text, kids[end], counter)
        else
            emit(io, file, mod, counter[], text, c)
        end
    end
end

for (dir, _, files) in walkdir(ROOT), f in sort(files)
    endswith(f, ".jl") || continue
    path = joinpath(dir, f)
    rel = relpath(path, dirname(ROOT))
    text = read(path, String)
    tree = parseall(SyntaxNode, text; filename = rel, ignore_errors = true)
    stmts(stdout, rel, "", text, tree, Ref(0))
end
```

</details>

<details><summary><code>measure.py</code>: parse each file and lower each statement</summary>

```python
"""Run each base/ statement through verne's lower driver (`ir`), and each file through the syntax driver
(`validate`). Writes results.tsv: the statement's columns from stmts.tsv, then its outcome:
`lowers`, `refused` (an `unreachable` in its top code), `refused-body` (in a method body only),
`error` (a parse or lowering error), `none` (no Expr), `timeout`, `bad-output`, or `module` (a module
statement, measured by its body's statements)."""
import subprocess, sys, pathlib, collections

D = pathlib.Path(sys.argv[1])
LOWER = str(D / "lower_driver_unproved")
SYNTAX = str(D / "syntax_driver_unproved")
PROBE = sys.argv[2]  # tools/shell/probe.sh

rows = [l.rstrip("\n").split("\t") for l in open(D / "stmts.tsv")]
by_file = collections.defaultdict(list)
for r in rows:
    by_file[r[0]].append(r)


def run(prog, inp, timeout):
    try:
        p = subprocess.run([PROBE, "--mem", "1G", prog], input=inp, capture_output=True, text=True, timeout=timeout)
        return p.stdout.splitlines()
    except subprocess.TimeoutExpired:
        return None


def outcome(line):
    if line in ("error", "none"):
        return line
    try:
        t = bytes.fromhex(line).decode(errors="replace")
    except ValueError:
        return "bad-output"
    if any(l == "unreachable" for l in t.splitlines()):
        top = t.split("\nbody\n")[0]
        return "refused" if "unreachable" in top.splitlines() else "refused-body"
    return "lowers"


out = open(D / "results.tsv", "w")
parse = open(D / "parse.tsv", "w")
for f, rs in sorted(by_file.items()):
    text = (D / f).read_bytes()
    v = run(SYNTAX, f"validate {text.hex()}\n", 120)
    errs = [d for d in (v[0] if v else "timeout").split(";") if ",error," in d]
    parse.write(f"{f}\t{len(errs)}\t{errs[0] if errs else '-'}\n")
    todo = [r for r in rs if "head:module" not in r[6].split()]
    lines = "".join(f"ir {text[int(r[4]):int(r[4]) + int(r[5])].hex()}\n" for r in todo)
    got = run(LOWER, lines, 300) if todo else []
    if got is None or len(got) != len(todo):
        got = []
        for r in todo:
            g = run(LOWER, f"ir {text[int(r[4]):int(r[4]) + int(r[5])].hex()}\n", 60)
            got.append(g[0] if g else "timeout")
    res = dict(zip((r[2] for r in todo), (g if g == "timeout" else outcome(g) for g in got)))
    for r in rs:
        out.write("\t".join(r + [res.get(r[2], "module")]) + "\n")
    out.flush()
    print(f, len(rs), file=sys.stderr)
```

</details>

<details><summary><code>analyze.py</code>: the gaps, the greedy order and the tables</summary>

```python
"""Tables for docs/design/base-inventory.md from results.tsv (outcomes), stmts.tsv (features) and parse.tsv."""
import collections, pathlib, sys

D = pathlib.Path(sys.argv[1])
ANNOT = {"@inline", "@noinline", "@inbounds", "@boundscheck", "@propagate_inbounds", "@nospecialize", "@specialize",
         "@assume_effects", "@constprop", "@noinfer", "@nospecializeinfer", "@inline_meta", "@pure", "@nexprs_meta"}


def gap_of(tok):
    """The gap a feature token belongs to, or None for a feature verne lowers."""
    kind, _, v = tok.partition(":")
    if kind == "macro":
        if v == "@doc":
            return "docstrings"
        if v in ANNOT or (v.startswith("@_") and v.endswith("_meta")):
            return "annotation macros (`@inline`, `@inbounds`, `@_*_meta`, …)"
        if v == "@eval":
            return "`@eval` (code generation)"
        if v == "@generated":
            return "`@generated` functions"
        if v.endswith("_str") or v.endswith("_cmd"):
            return "string macros (`r\"…\"`, `big\"…\"`, …)"
        if v == "@ccall":
            return "foreign calls (`ccall`, `@ccall`, `cglobal`, `llvmcall`)"
        return "other macro calls"
    table = {
        "head:module": "modules",
        "head:const": "`const` globals",
        "head:using": "`using`, `import`, `export`, `public`", "head:import": "`using`, `import`, `export`, `public`",
        "head:export": "`using`, `import`, `export`, `public`", "head:public": "`using`, `import`, `export`, `public`",
        "head:macro": "macro definitions",
        "sig:where": "methods with `where` (static parameters)",
        "sig:ptype-curly": "parametric types in a signature (`x::Vector{T}`)",
        "field:ptype-curly": "parametric types in a signature (`x::Vector{T}`)",
        "sig:ptype-dot": "qualified types in a signature (`x::Base.T`)",
        "field:ptype-dot": "qualified types in a signature (`x::Base.T`)",
        "sig:ptype-where": "methods with `where` (static parameters)",
        "sig:ptype-other": "computed types in a signature (`x::typeof(f)`)",
        "field:ptype-other": "computed types in a signature (`x::typeof(f)`)",
        "sig:anon": "unnamed parameters (`::Type{T}`)",
        "sig:kw": "keyword methods",
        "sig:rettype": "return types (`f(x)::T`)",
        "sig:dotted": "methods of another module's function (`Base.f(x) = …`)",
        "sig:callable": "callable objects (`(f::F)(x) = …`)",
        "sig:curly": "constructors with parameters (`T{S}(x) = …`)",
        "sig:pattern": "destructuring parameters (`f((a, b)) = …`)",
        "sig:other": "other method names",
        "dot:path": "calls through a module path (`Base.f(x)`)",
        "dot:call": "broadcast calls and assignments (`f.(x)`, `x .= y`)",
        "head:.=": "broadcast calls and assignments (`f.(x)`, `x .= y`)",
        "head:try": "`try`",
        "head:do": "`do` blocks",
        "head:comprehension": "comprehensions and generators", "head:generator": "comprehensions and generators",
        "head:typed_comprehension": "comprehensions and generators",
        "head:vect": "array literals", "head:hcat": "array literals", "head:vcat": "array literals",
        "head:typed_vcat": "array literals", "head:typed_hcat": "array literals", "head:ncat": "array literals",
        "head:typed_ncat": "array literals", "head:row": "array literals", "head:nrow": "array literals",
        "head:quote": "quoted code (`:(…)`, `quote`)", "head:$": "quoted code (`:(…)`, `quote`)",
        "struct:param": "parametric types (`struct S{T}`, `abstract type A{T}`)",
        "abstract:param": "parametric types (`struct S{T}`, `abstract type A{T}`)",
        "struct:inner": "inner constructors",
        "head:primitive": "`primitive type`",
        "head:::": "type assertions and typed declarations (`x::T`)",
        "decl:typed": "type assertions and typed declarations (`x::T`)",
        "assign:typed": "type assertions and typed declarations (`x::T`)",
        "call:ccall": "foreign calls (`ccall`, `@ccall`, `cglobal`, `llvmcall`)",
        "call:cglobal": "foreign calls (`ccall`, `@ccall`, `cglobal`, `llvmcall`)",
        "call:llvmcall": "foreign calls (`ccall`, `@ccall`, `cglobal`, `llvmcall`)",
        "lit:Float32": "`Float32` and `Float16` literals", "lit:Float16": "`Float32` and `Float16` literals",
        "head:'": "adjoint (`x'`)",
        "head:...": "splatting in calls (`f(xs...)`)",
        "alias:param": "parametric types (`struct S{T}`, `abstract type A{T}`)",
        "head:named_tuple": "named tuples",
        "closure:capture": "closures that capture variables",
        "assign:index": "indexed assignment (`a[i] = x`)",
        "call:curly": "calls of a parametric type (`Vector{T}(…)`)",
        "call:computed": "calls of a computed callee (`typeof(x)(…)`)",
    }
    return table.get(tok)


feats = {}
for l in open(D / "stmts.tsv"):
    f, mod, i, line, start, n, fs = l.rstrip("\n").split("\t")
    feats[(f, i)] = fs.split()
rows = []
for l in open(D / "results.tsv"):
    r = l.rstrip("\n").split("\t")
    f, mod, i, line, start, n, _, out = r
    toks = feats[(f, i)]
    # named tuples: a tuple whose first element is `=` (the Expr form) — the split marks `head:tuple` then `head:=`
    gaps = []
    for t in toks:
        g = gap_of(t)
        if g and g not in gaps:
            gaps.append(g)
    foreign = any(t in ("call:ccall", "call:cglobal", "call:llvmcall") for t in toks)
    if out == "module":
        ok = False
    elif out == "lowers":
        ok = not foreign
    else:
        ok = False
    if not ok and out in ("refused", "refused-body") and not gaps:
        gaps = ["unclassified"]
    if not ok and out in ("error", "timeout", "none", "bad-output"):
        gaps = gaps or [f"lowering {out}"]
    rows.append(dict(f=f, mod=mod, i=int(i), line=int(line), out=out, ok=ok, gaps=gaps if not ok else [], toks=toks))

parse = collections.defaultdict(lambda: (0, "-"))
for l in open(D / "parse.tsv"):
    f, n, first = l.rstrip("\n").split("\t")
    parse[f] = (int(n), first)

files = sorted({r["f"] for r in rows})
stopped = [r for r in rows if not r["ok"]]
print(f"files {len(files)} statements {len(rows)} lower {sum(r['ok'] for r in rows)} stopped {len(stopped)}")
print("outcomes", collections.Counter(r["out"] for r in rows))
print("parse errors:", [(f, parse[f]) for f in files if parse[f][0]])

first = collections.Counter(r["gaps"][0] for r in stopped)
anyg = collections.Counter(g for r in stopped for g in r["gaps"])
filefirst = collections.defaultdict(set)
for r in stopped:
    filefirst[r["gaps"][0]].add(r["f"])
fileany = collections.defaultdict(set)
for r in stopped:
    for g in r["gaps"]:
        fileany[g].add(r["f"])
# the first stop of each file: its first stopped statement in source order
file_stop = {}
for f in files:
    s = sorted((r for r in rows if r["f"] == f and not r["ok"]), key=lambda r: r["i"])
    file_stop[f] = s[0] if s else None
stopfirst = collections.Counter(file_stop[f]["gaps"][0] for f in files if file_stop[f])

ISSUE = {}  # gap_issues.tsv, if present: gap, tab, issue (the page's gap table)
for l in (open(D / "gap_issues.tsv") if (D / "gap_issues.tsv").exists() else []):
    g, i = l.rstrip("\n").split("\t")
    ISSUE[g] = i
print("\n## gaps: gap | files it stops | statements it stops | statements it stops first | files whose first stop it is | issue")
for g, n in sorted(anyg.items(), key=lambda kv: (-len(fileany[kv[0]]), -kv[1])):
    print(f"| {g} | {len(fileany[g])} | {n} | {first.get(g, 0)} | {stopfirst.get(g, 0)} | {ISSUE.get(g, 'none filed')} |")


def loads(f, L):
    if parse[f][0]:
        return False
    return all(r["ok"] or (r["gaps"] and set(r["gaps"]) <= L) for r in rows if r["f"] == f)


print("\n## greedy")
L = set()
freed = 0
candidates = [g for g in anyg if not g.startswith("lowering ") and g != "unclassified"]
for step in range(len(candidates)):
    best = None
    for g in candidates:
        if g in L:
            continue
        L2 = L | {g}
        n = sum(1 for r in stopped if set(r["gaps"]) <= L2)
        key = (n, anyg[g])
        if best is None or key > best[0]:
            best = (key, g, n)
    (_, g, n) = best
    L.add(g)
    nf = sum(loads(f, L) for f in files)
    print(f"| {step + 1} | {g} | {n - freed} | {n} | {nf} |")
    freed = n

print("\n## per file: file | statements | lower | first stop line | its gap")
for f in files:
    rs = [r for r in rows if r["f"] == f]
    s = file_stop[f]
    print(f"| {f} | {len(rs)} | {sum(r['ok'] for r in rs)} | {s['line'] if s else '-'} | {s['gaps'][0] if s else 'loads'} |")

print("\n## unclassified samples")
for r in [r for r in stopped if r["gaps"] == ["unclassified"]][:40]:
    print(r["f"], r["line"], r["out"], " ".join(t for t in r["toks"] if not t.startswith("head:block"))[:200])

print("\n## detector check: gaps found in statements that lower (false positives)")
fp = collections.Counter()
for r in rows:
    if r["out"] == "lowers":
        for t in r["toks"]:
            g = gap_of(t)
            if g:
                fp[(g, t)] += 1
for (g, t), n in fp.most_common():
    print(n, t, g)

print("\n## examples: gap | file:line of statements it stops first (up to 3, shortest)")
ex = collections.defaultdict(list)
for r in stopped:
    ex[r["gaps"][0]].append(r)
src = {}
for l in open(D / "stmts.tsv"):
    f, mod, i, line, start, n, fs = l.rstrip("\n").split("\t")
    src[(f, int(i))] = (int(start), int(n))
for g, rs in ex.items():
    rs = sorted(rs, key=lambda r: src[(r["f"], r["i"])][1])[:3]
    out = []
    for r in rs:
        s, n = src[(r["f"], r["i"])]
        text = open(D / r["f"], "rb").read()[s:s + n].decode(errors="replace").replace("\n", " ⏎ ")
        out.append(f"{r['f']}:{r['line']} `` {text[:80]} ``")
    print(g, "||", " ;; ".join(out))
```

</details>
