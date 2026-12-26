# The Base inventory: how far Julia 1.14's `base/` gets through Verne

The issue is #1992, under M11 (#30). This page measures each of the 200 `.jl` files under `base/`
of the reference Julia, 1.14.0-rc1 (commit `31c5bbd047`): does it parse, which of its top-level
statements lower, and what stops the rest. It feeds the horizon goal of loading upstream Base, and
the feature order review (#2019). It is a measurement, not a plan: it ranks the gaps by how much of
Base each one stops, and names the issue that would lift each. Its companion for the `stdlib/`
packages is [stdlib-inventory.md](stdlib-inventory.md), and the trajectory console's coverage map
shows both, file by file (#2541).

Measured on 2026-12-26 with Verne at `cef8551ab` (#2519's lower driver, which lowers each statement
as `Base`'s own code), by `tools/python/inventory.py`; every table on this page is from that one run,
regenerated for #2541. [Earlier measurements](#earlier-measurements) lowered as `Main`. The numbers
change as lowering grows; the [commands below](#regenerating-the-tables) regenerate every table.

## Summary

- **Parse.** All 200 files parse with no error, through Verne's syntax driver (`validate` of the
  whole file). No parse bug to file.
- **Lower.** Of the 14,335 top-level statements, 8,678 (61%) lower with no refused part. The other
  5,657 stop in lowering. 6 files lower in full (`ctypes.jl`, `docs/intrinsicsdocs.jl`,
  `download.jl`, `special/rem2pi.jl`, `special/rem_pio2.jl`, `traits.jl`); 10 files lower nothing,
  and 130 lower half or more. 199 of the statements that lower are `include("…")` calls, which lower
  as calls but load nothing here. 439 more lower but hold a `ccall` (see the notes below the gap
  table), and count as stopped.
- **Run.** Not measured: running Base is outside #1992's scope. Each file's statements do run in
  order inside the driver, so that later statements see the globals earlier ones define, but their
  results aren't checked.
- **Where files stop.** A file's first stop is its first statement, in source order, that doesn't
  lower. Docstrings are the first stop of 57 files; `using`/`import`, modules and `const` are the
  first stop of 75 more.
- **Lifted.** Seven gaps of the first measurement now lower: calls of a parametric type and of a
  computed callee (#1659), unnamed parameters, calls through a module path, callable objects, inner
  constructors and `do` blocks. No statement stops on one of them alone, and hundreds that lower
  hold one ([earlier measurements](#earlier-measurements)). They are no longer charged to the
  statements that hold them.
- **Unclassified.** 11 statements are refused with no detected gap; the notes below the gap table
  name them.

### The ten gaps that stop the most files

A gap *stops* a file when some statement of the file needs it: the file can't load in full until
the gap is lifted. "Statements it stops first" counts the statements in which this gap is the first
one met in reading order. The full table is [below](#every-gap).

| # | Gap | Files it stops | Statements it stops | Statements it stops first | Files it stops first | Issue |
|---:|---|---:|---:|---:|---:|---|
| 1 | docstrings | 146 | 997 | 952 | 57 | #2076 |
| 2 | parametric types in a signature (`x::Vector{T}`) | 145 | 1574 | 241 | 5 | #2088 |
| 3 | type assertions and typed declarations (`x::T`) | 143 | 963 | 46 | 0 | #2080 |
| 4 | annotation macros (`@inline`, `@inbounds`, `@_*_meta`, …) | 129 | 900 | 456 | 5 | #2077 |
| 5 | methods with `where` (static parameters) | 126 | 2008 | 1581 | 16 | #1519 |
| 6 | other macro calls | 125 | 723 | 226 | 0 | #1448 |
| 7 | splatting in calls (`f(xs...)`) | 112 | 650 | 32 | 0 | #2084 |
| 8 | indexed assignment (`a[i] = x`) | 103 | 478 | 73 | 2 | #2090 |
| 9 | keyword methods | 91 | 567 | 269 | 3 | #1851 |
| 10 | `const` globals | 86 | 211 | 107 | 10 | #1867 |

Lifting gaps greedily, each step taking the gap that makes the most statements lower in full
(every gap they hold lifted):

| Step | Gap lifted | Statements it frees | Statements that lower, of 14,335 | Files that lower in full, of 200 |
|---:|---|---:|---:|---:|
| 1 | methods with `where` (static parameters) | 414 | 9,092 | 6 |
| 2 | parametric types in a signature (`x::Vector{T}`) | 521 | 9,613 | 6 |
| 3 | foreign calls (`ccall`, `@ccall`, `cglobal`, `llvmcall`) | 270 | 9,883 | 7 |
| 4 | `using`, `import`, `export`, `public` | 233 | 10,116 | 10 |
| 5 | other macro calls | 200 | 10,316 | 10 |

Five gaps take lowering from 61% to 72% of Base's statements, but whole files come much later: only
18 files load in full after ten gaps, and 190 after all 37 (the other 10 hold an unclassified
statement). Most files hold a long tail of rarer forms.

### The gaps that stop the most statements alone

A statement whose only gap is this one stops on it alone: lifting the gap frees it at once. "In all"
counts every stopped statement that holds the gap. Lifted gaps aren't counted.

| # | Gap | Statements it stops alone | Statements it stops in all | Issue |
|---:|---|---:|---:|---|
| 1 | methods with `where` (static parameters) | 414 | 2008 | #1519 |
| 2 | `using`, `import`, `export`, `public` | 233 | 285 | #1998 (survey) |
| 3 | foreign calls (`ccall`, `@ccall`, `cglobal`, `llvmcall`) | 232 | 714 | #2083 |
| 4 | other macro calls | 124 | 723 | #1448 |
| 5 | methods of another module's function (`Base.f(x) = …`) | 96 | 325 | #2082 |
| 6 | qualified types in a signature (`x::Base.T`) | 61 | 132 | #2081 |
| 7 | parametric types (`struct S{T}`, `abstract type A{T}`) | 60 | 246 | #1702 |
| 8 | indexed assignment (`a[i] = x`) | 51 | 478 | #2090 |
| 9 | macro definitions | 51 | 216 | #1448 |
| 10 | `try` | 50 | 244 | #2091 |
| 11 | `Float32` and `Float16` literals | 39 | 82 | #1523 |
| 12 | return types (`f(x)::T`) | 38 | 107 | #2085 |
| 13 | closures that capture variables | 37 | 300 | #1658 |
| 14 | docstrings | 25 | 997 | #2076 |
| 15 | keyword methods | 24 | 567 | #1851 |
| 16 | parametric types in a signature (`x::Vector{T}`) | 23 | 1574 | #2088 |
| 17 | splatting in calls (`f(xs...)`) | 21 | 650 | #2084 |
| 18 | quoted code (`:(…)`, `quote`) | 20 | 318 | #1447 |
| 19 | computed types in a signature (`x::typeof(f)`) | 20 | 139 | #2088 |
| 20 | constructors with parameters (`T{S}(x) = …`) | 15 | 208 | #1237 |
| 21 | comprehensions and generators | 14 | 169 | #1996 (survey) |
| 22 | string macros (`r"…"`, `big"…"`, …) | 14 | 132 | #1448 |
| 23 | array literals | 13 | 113 | #1996 (survey) |
| 24 | `primitive type` | 10 | 15 | #1445 |
| 25 | broadcast calls and assignments (`f.(x)`, `x .= y`) | 7 | 64 | #2093 |
| 26 | type assertions and typed declarations (`x::T`) | 6 | 963 | #2080 |
| 27 | destructuring parameters (`f((a, b)) = …`) | 6 | 35 | #2079 |
| 28 | modules | 5 | 58 | #1998 (survey) |
| 29 | a Vararg of a curly in a signature (`f(xs::Union{…}...)`) | 4 | 59 | #1048 |
| 30 | annotation macros (`@inline`, `@inbounds`, `@_*_meta`, …) | 3 | 900 | #2077 |
| 31 | `@eval` (code generation) | 2 | 165 | #1447 |
| 32 | named tuples | 2 | 64 | #2044 |
| 33 | supertype tests (`a >: T`) | 2 | 9 | #2521 |
| 34 | `const` globals | 1 | 211 | #1867 |
| 35 | bounded curlies and `where` as expressions (`Vector{<:T}`, `A{T} where T`) | 1 | 57 | #2450 |
| 36 | other method names | 0 | 84 | #1447 |
| 37 | `@generated` functions | 0 | 22 | #2092 |

## Every gap

Ordered by the files each stops. "Files it stops first" counts the files whose first stop is this
gap. "(survey)" marks a needs-survey issue, which files the tasks for its area. The issues numbered
from #2076 up were filed by this inventory.

| # | Gap | Files it stops | Statements it stops | Statements it stops first | Files it stops first | Issue |
|---:|---|---:|---:|---:|---:|---|
| 1 | docstrings | 146 | 997 | 952 | 57 | #2076 |
| 2 | parametric types in a signature (`x::Vector{T}`) | 145 | 1574 | 241 | 5 | #2088 |
| 3 | type assertions and typed declarations (`x::T`) | 143 | 963 | 46 | 0 | #2080 |
| 4 | annotation macros (`@inline`, `@inbounds`, `@_*_meta`, …) | 129 | 900 | 456 | 5 | #2077 |
| 5 | methods with `where` (static parameters) | 126 | 2008 | 1581 | 16 | #1519 |
| 6 | other macro calls | 125 | 723 | 226 | 0 | #1448 |
| 7 | splatting in calls (`f(xs...)`) | 112 | 650 | 32 | 0 | #2084 |
| 8 | indexed assignment (`a[i] = x`) | 103 | 478 | 73 | 2 | #2090 |
| 9 | keyword methods | 91 | 567 | 269 | 3 | #1851 |
| 10 | `const` globals | 86 | 211 | 107 | 10 | #1867 |
| 11 | `using`, `import`, `export`, `public` | 83 | 285 | 235 | 33 | #1998 (survey) |
| 12 | closures that capture variables | 82 | 300 | 61 | 0 | #1658 |
| 13 | foreign calls (`ccall`, `@ccall`, `cglobal`, `llvmcall`) | 81 | 714 | 300 | 7 | #2083 |
| 14 | quoted code (`:(…)`, `quote`) | 81 | 318 | 51 | 1 | #1447 |
| 15 | parametric types (`struct S{T}`, `abstract type A{T}`) | 73 | 246 | 90 | 5 | #1702 |
| 16 | comprehensions and generators | 61 | 169 | 26 | 1 | #1996 (survey) |
| 17 | macro definitions | 55 | 216 | 81 | 0 | #1448 |
| 18 | methods of another module's function (`Base.f(x) = …`) | 53 | 325 | 196 | 4 | #2082 |
| 19 | `try` | 51 | 244 | 81 | 3 | #2091 |
| 20 | constructors with parameters (`T{S}(x) = …`) | 51 | 208 | 17 | 0 | #1237 |
| 21 | modules | 51 | 58 | 44 | 32 | #1998 (survey) |
| 22 | `@eval` (code generation) | 48 | 165 | 135 | 2 | #1447 |
| 23 | array literals | 46 | 113 | 26 | 0 | #1996 (survey) |
| 24 | computed types in a signature (`x::typeof(f)`) | 45 | 139 | 41 | 0 | #2088 |
| 25 | qualified types in a signature (`x::Base.T`) | 35 | 132 | 88 | 1 | #2081 |
| 26 | string macros (`r"…"`, `big"…"`, …) | 34 | 132 | 17 | 1 | #1448 |
| 27 | other method names | 29 | 84 | 0 | 0 | #1447 |
| 28 | bounded curlies and `where` as expressions (`Vector{<:T}`, `A{T} where T`) | 26 | 57 | 2 | 0 | #2450 |
| 29 | return types (`f(x)::T`) | 25 | 107 | 76 | 2 | #2085 |
| 30 | broadcast calls and assignments (`f.(x)`, `x .= y`) | 25 | 64 | 10 | 0 | #2093 |
| 31 | named tuples | 19 | 64 | 3 | 0 | #2044 |
| 32 | a Vararg of a curly in a signature (`f(xs::Union{…}...)`) | 19 | 59 | 11 | 0 | #1048 |
| 33 | destructuring parameters (`f((a, b)) = …`) | 13 | 35 | 10 | 0 | #2079 |
| 34 | unclassified | 10 | 11 | 11 | 0 | — |
| 35 | `Float32` and `Float16` literals | 8 | 82 | 39 | 3 | #1523 |
| 36 | `@generated` functions | 7 | 22 | 11 | 0 | #2092 |
| 37 | `primitive type` | 4 | 15 | 10 | 0 | #1445 |
| 38 | supertype tests (`a >: T`) | 4 | 9 | 2 | 1 | #2521 |

Notes on some rows:

- **Foreign calls.** `ccall(…)` lowers today, but as a call of a global named `ccall` (#2083), not
  as Julia's `foreigncall`. Such statements count as stopped: 439 of them would lower otherwise. (#2511 has since lowered
  `ccall` to `foreigncall`, after this measurement's driver; the count stands until the inventory
  decides how to count a foreign call that lowers but can't run portably, #2083.)
- **Qualified types in a signature** (`x::Base.T`) are still #2081's, though calls through a module
  path (`Base.f(x)`) are lifted.
- **Other method names** are names written by interpolation inside `@eval` (`$f(x) = …`). The gap
  never stops a statement first: `@eval` always comes before it.
- **Unclassified.** 11 statements are refused but hold no form a detector names, or only lifted
  ones: `abstract type AbstractTerminal <: Base.AbstractPipe` (a supertype through a module path)
  and `broadcast.jl:110`, `struct ArrayConflict <: AbstractArrayStyle{Any} end` (a supertype that is
  a curly: `struct A <: AbstractVector{Any} end` is refused, `struct A <: B end` lowers; #2541 found
  it, once `broadcast.jl`'s module body was split; #2560 gives these forms detectors);
  four whose refused part this method doesn't find (`asyncmap.jl:325`, `binaryplatforms.jl:222`,
  `gmp.jl:159`, `pair.jl:44`); and five that hold only lifted forms, so that something else in each
  is refused: `boot.jl:1195` and `:1196` (callable-object methods), `docs/core.jl:7` (an inner
  constructor), `errorshow.jl:1227` and `stat.jl:208`. Seven more were unclassified until #2532's
  detectors: the Vararg of a curly (`bitarray.jl:1878`, `multidimensional.jl:89`,
  `reshapedarray.jl:115`, `tuple.jl:428`), `>:` (`missing.jl:41`, `some.jl:27`) and `where` as an
  expression (`essentials.jl:513`).

### The greedy order in full

| Step | Gap lifted | Statements it frees | Statements that lower, of 14,335 | Files that lower in full, of 200 |
|---:|---|---:|---:|---:|
| 1 | methods with `where` (static parameters) | 414 | 9,092 | 6 |
| 2 | parametric types in a signature (`x::Vector{T}`) | 521 | 9,613 | 6 |
| 3 | foreign calls (`ccall`, `@ccall`, `cglobal`, `llvmcall`) | 270 | 9,883 | 7 |
| 4 | `using`, `import`, `export`, `public` | 233 | 10,116 | 10 |
| 5 | other macro calls | 200 | 10,316 | 10 |
| 6 | docstrings | 209 | 10,525 | 10 |
| 7 | annotation macros (`@inline`, `@inbounds`, `@_*_meta`, …) | 223 | 10,748 | 13 |
| 8 | type assertions and typed declarations (`x::T`) | 225 | 10,973 | 15 |
| 9 | keyword methods | 278 | 11,251 | 17 |
| 10 | splatting in calls (`f(xs...)`) | 294 | 11,545 | 18 |
| 11 | indexed assignment (`a[i] = x`) | 288 | 11,833 | 23 |
| 12 | methods of another module's function (`Base.f(x) = …`) | 238 | 12,071 | 24 |
| 13 | closures that capture variables | 205 | 12,276 | 24 |
| 14 | `try` | 191 | 12,467 | 25 |
| 15 | constructors with parameters (`T{S}(x) = …`) | 144 | 12,611 | 26 |
| 16 | parametric types (`struct S{T}`, `abstract type A{T}`) | 176 | 12,787 | 33 |
| 17 | macro definitions | 119 | 12,906 | 35 |
| 18 | qualified types in a signature (`x::Base.T`) | 116 | 13,022 | 38 |
| 19 | quoted code (`:(…)`, `quote`) | 115 | 13,137 | 40 |
| 20 | string macros (`r"…"`, `big"…"`, …) | 110 | 13,247 | 40 |
| 21 | comprehensions and generators | 107 | 13,354 | 47 |
| 22 | `const` globals | 107 | 13,461 | 53 |
| 23 | computed types in a signature (`x::typeof(f)`) | 104 | 13,565 | 58 |
| 24 | return types (`f(x)::T`) | 103 | 13,668 | 63 |
| 25 | array literals | 87 | 13,755 | 71 |
| 26 | `@eval` (code generation) | 79 | 13,834 | 78 |
| 27 | `Float32` and `Float16` literals | 79 | 13,913 | 82 |
| 28 | other method names | 71 | 13,984 | 91 |
| 29 | broadcast calls and assignments (`f.(x)`, `x .= y`) | 53 | 14,037 | 96 |
| 30 | named tuples | 55 | 14,092 | 104 |
| 31 | a Vararg of a curly in a signature (`f(xs::Union{…}...)`) | 52 | 14,144 | 115 |
| 32 | bounded curlies and `where` as expressions (`Vector{<:T}`, `A{T} where T`) | 50 | 14,194 | 129 |
| 33 | modules | 49 | 14,243 | 164 |
| 34 | destructuring parameters (`f((a, b)) = …`) | 35 | 14,278 | 176 |
| 35 | `@generated` functions | 22 | 14,300 | 183 |
| 36 | `primitive type` | 15 | 14,315 | 186 |
| 37 | supertype tests (`a >: T`) | 9 | 14,324 | 190 |

### Earlier measurements

Statements that lower, by measurement: 3,332 at `40a7b86f` (2026-12-25, lowered as `Main`), 6,318 at
`4c4a8de4` (2026-12-26, as `Main`), 7,823 as `Main` and 8,018 as `Base` with #2449's driver, all of
13,273 statements. Lowering as `Base` (`ir T base`, #2449) resolves Base's annotation macros written bare
(`@propagate_inbounds`, `@constprop`, `@assume_effects`, `@_*_meta`), and the effects' hints become `meta`
statements: at that measurement, gap 4 (annotation macros) fell from 1,023 statements stopped to 832.
This page's 8,678 of 14,335 are the same driver's: the 1,062 more statements are
the bodies of the 14 modules written under a docstring (`"…" module M … end`: `broadcast.jl`,
`iterators.jl`, `meta.jl`, `docs/Docs.jl`, …), which the split took as one statement each until
#2541. Between the first two, the files that lower in full went from none
to 4. Seven gaps are now lifted, each
decided by `inventory.py analyze`'s lifted check: no stopped statement holds the gap alone (at most 2, each read
and listed as unclassified above), and many statements that lower hold it. A lifted gap is in
`LIFTED`, and is no longer charged to a statement that holds it.

| Gap lifted | Issue | Stopped statements holding it | ... holding nothing else | Statements that lower holding it |
|---|---|---:|---:|---:|
| unnamed parameters (`::Type{T}`) | #2078 | 1293 | 2 | 610 |
| calls of a parametric type (`Vector{T}(…)`) | #2089 | 686 | 0 | 187 |
| calls through a module path (`Base.f(x)`) | #2081 | 627 | 1 | 242 |
| calls of a computed callee (`typeof(x)(…)`) | #2086 | 237 | 0 | 53 |
| `do` blocks | #1660 | 138 | 0 | 8 |
| inner constructors | #1700 | 115 | 1 | 58 |
| callable objects (`(f::F)(x) = …`) | #2086 | 80 | 2 | 22 |

#1659 lowers any callee that isn't a name, a curly included, which lifts both kinds of call. #2081
and #2086 stay open for their other parts: signature types through a module path, and callable
objects' remaining forms. The first measurement's ten largest gaps by statements stopped:

| Gap | 2026-12-25 | 2026-12-26 |
|---|---:|---:|
| parametric types in a signature (`x::Vector{T}`) | 2,192 | 2,192 |
| docstrings | 2,079 | 1,077 |
| unnamed parameters (`::Type{T}`) | 1,903 | lifted |
| annotation macros (`@inline`, `@inbounds`, `@_*_meta`, …) | 1,856 | 1,286 |
| methods with `where` (static parameters) | 1,836 | 1,836 |
| type assertions and typed declarations (`x::T`) | 1,381 | 1,312 |
| splatting in calls (`f(xs...)`) | 1,044 | 1,037 |
| calls of a parametric type (`Vector{T}(…)`) | 873 | lifted |
| calls through a module path (`Base.f(x)`) | 869 | lifted |
| `const` globals | 863 | 213 |

## How it was measured

Lowering doesn't say why it refuses. It replaces each form it doesn't support with an
`unreachable` statement, with no reason attached (`linearize.rt`'s `unsupported`, and desugar's
`bad`). So the measurement has two halves:

1. **What lowers.** Each file is split into its top-level statements, descending into `module`
   bodies, by Julia's own `JuliaSyntax` (`inventory_split.jl`). Each statement is sent, in source order,
   through one session of Verne's lower driver per file (`ir T base`, which expands a statement as
   `Base`'s own code, #2449, as Julia lowers `base/` inside `Base`, then lowers it with the globals
   defined so far and runs it). A statement *lowers* when neither its top-level code
   nor any method body it defines holds an `unreachable`. No statement gave a lowering error, an
   empty result or a timeout.
2. **Why the rest stop.** Each statement's syntax is scanned for forms that probes of the driver
   showed are refused. `inventory_split.jl` lists the forms in reading order, and `inventory.py` maps each to
   its gap. A stopped statement's gaps are the gaps of its forms; its *first* gap is the first one
   met. The detectors were refined until every refused statement but 10 has one. As a check from
   the other side, no detector fired on a statement that lowered, except `ccall` (counted on
   purpose, above) and three statements. A gap lowering has since lifted fires on many that lower:
   the lifted check (`inventory.py analyze`) prints, for each gap, the stopped statements that hold it, those
   that hold it alone, and the statements that lower holding it, and a gap is lifted (`LIFTED`) when
   the second is near none and the third is large.

   Two detectors were added on 2026-12-26 (#2522), each checked by `inventory_split_test.jl`: a destructured
   parameter with a type, `(_, len, _)::Tuple{…}`, is a destructuring parameter (#2079), and a `:ref`
   among a tuple assignment's targets, `a[i], a[j] = a[j], a[i]`, is indexed assignment (#2090).
   Analyzed again over #2449's measurement (main at `0bdff4f1`, lowered both as `Main` and as
   `Base`, where both rows were as before, before this page's regeneration), destructuring parameters stop 32 statements (24 before)
   in 13 files (10), 8 of them first (6), and indexed assignment stops 458 (447); 3 of the 19 are
   `module` statements. Neither stops a new statement alone: each holds another gap too, an
   annotation macro in all but three. Lowering as `Base`, 7 of them had held annotation macros and
   nothing else that a detector saw (multidimensional.jl:712–713, combinatorics.jl:104 and 115, and
   sort.jl:1227, 2408 and 2434), so of the 10 statements that annotation macros stopped alone there (#2449), 3
   are left: multidimensional.jl:1641, promotion.jl:202 and toml/printer.jl:266. Neither detector fires on a statement that lowers. The gap tables' rows for the two gaps
   gave these counts then.

   Three more were added the same day (#2532), for those 3 statements' forms, each with an issue:
   a `...` parameter whose type is a curly, `i::Union{Integer, CartesianIndex}...`, is a Vararg of
   a curly (#1048; `plain` took the curly, and the `...` was dropped); `a >: T` is a supertype test
   (#2521; `inventory_split.jl` marked `head:>:` already, and `inventory.py` mapped it to no gap); and a curly
   with a bound, `AbstractArray{<:AbstractDict}`, or a `where`, met outside a signature, is a bounded
   curly or `where` as an expression (#2450). toml/printer.jl:266 was bisected with the driver to
   `f() = Vector{<:Integer}`, refused in the body; its closure and `@nospecialize` lower. A
   docstring of a bare signature, `"…" f(::Type{<:T})`, documents methods without evaluating the
   signature, so its forms are no longer marked; that removes a false hit of the new detector on
   float.jl:1053, which lowers, and 67 of `x::T`'s. Analyzed again over #2449's measurement, as
   `Main` and as `Base` alike: the Vararg of a curly stops 59 statements in 19 files, 11 of them
   first and 3 alone; supertype tests 9 in 4 files, 2 first and 2 alone; bounded curlies and `where`
   52 in 26 files, 2 first, none alone. Unclassified statements go from 17 to 10. Lowered as
   `Base`, no statement is now stopped with annotation macros as its only detected gap (3 before);
   as `Main`, 78 are (81). The other changes are small: `x::T` stops 945 statements as `Main`
   (949), splatting 629 (630) and quoted code 291 (292); of the 15 statements the new gaps stop
   first, 7 were unclassified and 8 had another gap first (splatting 3, parametric types in a
   signature 2, `x::T`, comprehensions and annotation macros 1 each). None of
   the three detectors fires on a statement that lowers. The gap tables have rows for the three
   gaps and the new unclassified count; the rest of the tables are as before.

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
| `base/Base.jl` | 180 | 138 | 10 | `@eval` (code generation) |
| `base/Base_compiler.jl` | 144 | 112 | 3 | modules |
| `base/Enums.jl` | 23 | 4 | 3 | modules |
| `base/Terminals.jl` | 65 | 50 | 3 | modules |
| `base/abstractarray.jl` | 492 | 314 | 16 | methods with `where` (static parameters) |
| `base/abstractarraymath.jl` | 55 | 43 | 48 | docstrings |
| `base/abstractdict.jl` | 78 | 49 | 48 | parametric types (`struct S{T}`, `abstract type A{T}`) |
| `base/abstractset.jl` | 75 | 65 | 3 | methods with `where` (static parameters) |
| `base/accumulate.jl` | 27 | 8 | 7 | methods with `where` (static parameters) |
| `base/anyall.jl` | 14 | 12 | 117 | `@eval` (code generation) |
| `base/array.jl` | 277 | 137 | 17 | docstrings |
| `base/arraymath.jl` | 23 | 10 | 12 | methods with `where` (static parameters) |
| `base/arrayshow.jl` | 35 | 22 | 36 | docstrings |
| `base/asyncevent.jl` | 27 | 10 | 5 | docstrings |
| `base/asyncmap.jl` | 28 | 15 | 3 | `using`, `import`, `export`, `public` |
| `base/atomics.jl` | 41 | 21 | 3 | `using`, `import`, `export`, `public` |
| `base/baseext.jl` | 18 | 4 | 17 | methods with `where` (static parameters) |
| `base/binaryplatforms.jl` | 88 | 56 | 3 | modules |
| `base/bitarray.jl` | 194 | 125 | 7 | docstrings |
| `base/bitset.jl` | 58 | 49 | 13 | `const` globals |
| `base/bool.jl` | 42 | 38 | 3 | `using`, `import`, `export`, `public` |
| `base/boot.jl` | 389 | 286 | 217 | `using`, `import`, `export`, `public` |
| `base/broadcast.jl` | 363 | 255 | 3 | docstrings |
| `base/c.jl` | 27 | 9 | 5 | docstrings |
| `base/cartesian.jl` | 35 | 16 | 3 | modules |
| `base/channels.jl` | 45 | 19 | 3 | docstrings |
| `base/char.jl` | 77 | 60 | 3 | `using`, `import`, `export`, `public` |
| `base/checked.jl` | 71 | 34 | 5 | docstrings |
| `base/client.jl` | 74 | 52 | 34 | `try` |
| `base/cmd.jl` | 96 | 79 | 13 | parametric types in a signature (`x::Vector{T}`) |
| `base/cmem.jl` | 4 | 0 | 3 | docstrings |
| `base/combinatorics.jl` | 31 | 15 | 5 | `const` globals |
| `base/complex.jl` | 169 | 129 | 3 | docstrings |
| `base/condition.jl` | 36 | 31 | 57 | docstrings |
| `base/coreio.jl` | 23 | 21 | 23 | return types (`f(x)::T`) |
| `base/coreir.jl` | 10 | 5 | 3 | methods of another module's function (`Base.f(x) = …`) |
| `base/cpuid.jl` | 25 | 14 | 3 | modules |
| `base/ctypes.jl` | 14 | 14 | — | loads |
| `base/deepcopy.jl` | 14 | 4 | 37 | parametric types in a signature (`x::Vector{T}`) |
| `base/deprecated.jl` | 76 | 27 | 22 | `const` globals |
| `base/dict.jl` | 109 | 52 | 3 | methods with `where` (static parameters) |
| `base/div.jl` | 52 | 36 | 139 | parametric types in a signature (`x::Vector{T}`) |
| `base/docs/Docs.jl` | 86 | 48 | 3 | docstrings |
| `base/docs/basedocs.jl` | 198 | 130 | 4 | modules |
| `base/docs/bindings.jl` | 14 | 12 | 36 | quoted code (`:(…)`, `quote`) |
| `base/docs/core.jl` | 10 | 7 | 3 | modules |
| `base/docs/intrinsicsdocs.jl` | 29 | 29 | — | loads |
| `base/docs/utils.jl` | 18 | 3 | 5 | `using`, `import`, `export`, `public` |
| `base/download.jl` | 4 | 4 | — | loads |
| `base/env.jl` | 23 | 14 | 3 | `const` globals |
| `base/error.jl` | 27 | 11 | 42 | docstrings |
| `base/errorshow.jl` | 111 | 70 | 38 | qualified types in a signature (`x::Base.T`) |
| `base/essentials.jl` | 156 | 92 | 3 | `using`, `import`, `export`, `public` |
| `base/experimental.jl` | 40 | 8 | 3 | docstrings |
| `base/exports.jl` | 2 | 0 | 4 | `using`, `import`, `export`, `public` |
| `base/expr.jl` | 93 | 41 | 9 | docstrings |
| `base/fastmath.jl` | 64 | 22 | 26 | modules |
| `base/file.jl` | 113 | 49 | 5 | `using`, `import`, `export`, `public` |
| `base/filesystem.jl` | 81 | 53 | 103 | `using`, `import`, `export`, `public` |
| `base/flfrontend.jl` | 4 | 1 | 5 | parametric types in a signature (`x::Vector{T}`) |
| `base/float.jl` | 185 | 132 | 5 | `using`, `import`, `export`, `public` |
| `base/floatfuncs.jl` | 66 | 48 | 36 | `Float32` and `Float16` literals |
| `base/gcutils.jl` | 24 | 10 | 93 | methods with `where` (static parameters) |
| `base/generator.jl` | 34 | 27 | 3 | docstrings |
| `base/genericmemory.jl` | 53 | 32 | 62 | `using`, `import`, `export`, `public` |
| `base/gmp.jl` | 241 | 152 | 3 | modules |
| `base/hamt.jl` | 39 | 19 | 1 | modules |
| `base/hashing.jl` | 56 | 48 | 44 | annotation macros (`@inline`, `@inbounds`, `@_*_meta`, …) |
| `base/iddict.jl` | 27 | 9 | 3 | docstrings |
| `base/idset.jl` | 21 | 13 | 3 | docstrings |
| `base/indices.jl` | 116 | 101 | 3 | docstrings |
| `base/initdefs.jl` | 53 | 38 | 27 | docstrings |
| `base/int.jl` | 199 | 143 | 26 | `const` globals |
| `base/intfuncs.jl` | 116 | 69 | 5 | docstrings |
| `base/io.jl` | 155 | 95 | 263 | keyword methods |
| `base/iobuffer.jl` | 78 | 53 | 33 | parametric types (`struct S{T}`, `abstract type A{T}`) |
| `base/iostream.jl` | 49 | 9 | 5 | `const` globals |
| `base/irrationals.jl` | 83 | 50 | 21 | docstrings |
| `base/iterators.jl` | 368 | 254 | 3 | docstrings |
| `base/libc.jl` | 71 | 27 | 3 | modules |
| `base/libdl.jl` | 53 | 29 | 3 | modules |
| `base/libuv.jl` | 47 | 25 | 8 | foreign calls (`ccall`, `@ccall`, `cglobal`, `llvmcall`) |
| `base/linked_list.jl` | 22 | 6 | 3 | parametric types (`struct S{T}`, `abstract type A{T}`) |
| `base/linking.jl` | 38 | 24 | 2 | modules |
| `base/loading.jl` | 355 | 187 | 8 | foreign calls (`ccall`, `@ccall`, `cglobal`, `llvmcall`) |
| `base/loading_cache.jl` | 18 | 8 | 30 | `try` |
| `base/lock.jl` | 63 | 21 | 5 | docstrings |
| `base/locks-mt.jl` | 12 | 2 | 3 | `using`, `import`, `export`, `public` |
| `base/logging/ConsoleLogger.jl` | 12 | 7 | 37 | keyword methods |
| `base/logging/logging.jl` | 80 | 53 | 3 | modules |
| `base/math.jl` | 117 | 76 | 3 | modules |
| `base/mathconstants.jl` | 27 | 2 | 3 | docstrings |
| `base/meta.jl` | 47 | 22 | 3 | docstrings |
| `base/methodshow.jl` | 32 | 15 | 6 | string macros (`r"…"`, `big"…"`, …) |
| `base/missing.jl` | 91 | 58 | 41 | supertype tests (`a >: T`) |
| `base/module.jl` | 7 | 5 | 16 | indexed assignment (`a[i] = x`) |
| `base/mpfr.jl` | 249 | 107 | 3 | modules |
| `base/multidimensional.jl` | 329 | 173 | 4 | modules |
| `base/multimedia.jl` | 51 | 30 | 3 | modules |
| `base/multinverses.jl` | 24 | 11 | 3 | modules |
| `base/namedtuple.jl` | 85 | 36 | 3 | `using`, `import`, `export`, `public` |
| `base/ntuple.jl` | 7 | 0 | 5 | docstrings |
| `base/number.jl` | 63 | 54 | 6 | methods with `where` (static parameters) |
| `base/opaque_closure.jl` | 5 | 0 | 3 | docstrings |
| `base/operators.jl` | 146 | 120 | 61 | `using`, `import`, `export`, `public` |
| `base/optimized_generics.jl` | 7 | 4 | 3 | modules |
| `base/options.jl` | 11 | 8 | 79 | foreign calls (`ccall`, `@ccall`, `cglobal`, `llvmcall`) |
| `base/ordering.jl` | 37 | 26 | 3 | modules |
| `base/osinfo.jl` | 14 | 11 | 4 | `using`, `import`, `export`, `public` |
| `base/osutils.jl` | 1 | 0 | 3 | docstrings |
| `base/pair.jl` | 20 | 14 | 40 | methods with `where` (static parameters) |
| `base/parse.jl` | 33 | 12 | 37 | keyword methods |
| `base/parsers/Parsers.jl` | 11 | 7 | 3 | docstrings |
| `base/parsers/floats.jl` | 36 | 21 | 15 | parametric types in a signature (`x::Vector{T}`) |
| `base/parsers/ints.jl` | 16 | 10 | 10 | annotation macros (`@inline`, `@inbounds`, `@_*_meta`, …) |
| `base/partr.jl` | 18 | 4 | 3 | modules |
| `base/path.jl` | 40 | 20 | 5 | `using`, `import`, `export`, `public` |
| `base/pcre.jl` | 38 | 15 | 5 | modules |
| `base/permuteddimsarray.jl` | 35 | 6 | 3 | modules |
| `base/pkgid.jl` | 8 | 5 | 12 | foreign calls (`ccall`, `@ccall`, `cglobal`, `llvmcall`) |
| `base/pointer.jl` | 50 | 25 | 23 | methods with `where` (static parameters) |
| `base/precompilation.jl` | 144 | 66 | 1 | modules |
| `base/process.jl` | 93 | 58 | 49 | foreign calls (`ccall`, `@ccall`, `cglobal`, `llvmcall`) |
| `base/promotion.jl` | 94 | 56 | 25 | annotation macros (`@inline`, `@inbounds`, `@_*_meta`, …) |
| `base/public.jl` | 1 | 0 | 3 | `using`, `import`, `export`, `public` |
| `base/range.jl` | 278 | 148 | 5 | methods with `where` (static parameters) |
| `base/rational.jl` | 134 | 83 | 3 | docstrings |
| `base/rawbigfloats.jl` | 22 | 12 | 7 | methods with `where` (static parameters) |
| `base/reduce.jl` | 137 | 76 | 19 | return types (`f(x)::T`) |
| `base/reducedim.jl` | 103 | 52 | 6 | methods with `where` (static parameters) |
| `base/reflection.jl` | 60 | 20 | 3 | docstrings |
| `base/refpointer.jl` | 38 | 12 | 3 | `using`, `import`, `export`, `public` |
| `base/refvalue.jl` | 7 | 3 | 5 | parametric types (`struct S{T}`, `abstract type A{T}`) |
| `base/regex.jl` | 81 | 60 | 70 | `try` |
| `base/reinterpretarray.jl` | 110 | 28 | 3 | docstrings |
| `base/reshapedarray.jl` | 125 | 85 | 3 | `using`, `import`, `export`, `public` |
| `base/rounding.jl` | 74 | 41 | 3 | modules |
| `base/runtime_internals.jl` | 232 | 148 | 5 | docstrings |
| `base/ryu/Ryu.jl` | 19 | 11 | 1 | modules |
| `base/ryu/exp.jl` | 1 | 0 | 1 | methods with `where` (static parameters) |
| `base/ryu/fixed.jl` | 1 | 0 | 1 | methods with `where` (static parameters) |
| `base/ryu/shortest.jl` | 2 | 0 | 1 | docstrings |
| `base/ryu/utils.jl` | 47 | 35 | 44 | docstrings |
| `base/scopedvalues.jl` | 30 | 11 | 3 | modules |
| `base/secretbuffer.jl` | 30 | 24 | 3 | docstrings |
| `base/set.jl` | 101 | 47 | 3 | docstrings |
| `base/shell.jl` | 17 | 6 | 7 | docstrings |
| `base/show.jl` | 299 | 211 | 3 | `using`, `import`, `export`, `public` |
| `base/simdloop.jl` | 13 | 8 | 5 | modules |
| `base/slicearray.jl` | 23 | 13 | 1 | docstrings |
| `base/some.jl` | 24 | 14 | 3 | docstrings |
| `base/sort.jl` | 182 | 84 | 3 | modules |
| `base/special/cbrt.jl` | 6 | 3 | 38 | docstrings |
| `base/special/exp.jl` | 80 | 44 | 7 | `Float32` and `Float16` literals |
| `base/special/hyperbolic.jl` | 35 | 15 | 23 | `Float32` and `Float16` literals |
| `base/special/log.jl` | 30 | 22 | 11 | `using`, `import`, `export`, `public` |
| `base/special/pow.jl` | 11 | 8 | 34 | annotation macros (`@inline`, `@inbounds`, `@_*_meta`, …) |
| `base/special/rem2pi.jl` | 16 | 16 | — | loads |
| `base/special/rem_pio2.jl` | 7 | 7 | — | loads |
| `base/special/trig.jl` | 173 | 107 | 28 | methods with `where` (static parameters) |
| `base/stacktraces.jl` | 33 | 17 | 3 | docstrings |
| `base/stat.jl` | 51 | 38 | 5 | `using`, `import`, `export`, `public` |
| `base/stream.jl` | 148 | 90 | 3 | `using`, `import`, `export`, `public` |
| `base/strings/annotated.jl` | 81 | 56 | 6 | docstrings |
| `base/strings/annotated_io.jl` | 58 | 38 | 43 | comprehensions and generators |
| `base/strings/basic.jl` | 92 | 67 | 3 | `using`, `import`, `export`, `public` |
| `base/strings/cstring.jl` | 46 | 33 | 3 | `using`, `import`, `export`, `public` |
| `base/strings/io.jl` | 43 | 27 | 5 | docstrings |
| `base/strings/lazy.jl` | 14 | 11 | 1 | docstrings |
| `base/strings/search.jl` | 62 | 52 | 17 | `const` globals |
| `base/strings/string.jl` | 71 | 51 | 3 | docstrings |
| `base/strings/strings.jl` | 8 | 6 | 7 | `using`, `import`, `export`, `public` |
| `base/strings/stringview.jl` | 47 | 32 | 1 | `const` globals |
| `base/strings/substring.jl` | 54 | 36 | 49 | docstrings |
| `base/strings/unicode.jl` | 122 | 92 | 4 | modules |
| `base/strings/util.jl` | 105 | 60 | 3 | docstrings |
| `base/subarray.jl` | 158 | 122 | 3 | parametric types (`struct S{T}`, `abstract type A{T}`) |
| `base/summarysize.jl` | 16 | 5 | 12 | foreign calls (`ccall`, `@ccall`, `cglobal`, `llvmcall`) |
| `base/syntax.jl` | 91 | 67 | 3 | `const` globals |
| `base/sysimg.jl` | 10 | 5 | 6 | `using`, `import`, `export`, `public` |
| `base/sysinfo.jl` | 47 | 24 | 9 | `using`, `import`, `export`, `public` |
| `base/task.jl` | 93 | 45 | 5 | methods of another module's function (`Base.f(x) = …`) |
| `base/terminfo.jl` | 28 | 17 | 8 | docstrings |
| `base/terminfo_data.jl` | 6 | 2 | 164 | `const` globals |
| `base/threadcall.jl` | 6 | 3 | 6 | docstrings |
| `base/threadingconstructs.jl` | 42 | 14 | 3 | `using`, `import`, `export`, `public` |
| `base/threads.jl` | 4 | 3 | 3 | docstrings |
| `base/threads_overloads.jl` | 3 | 0 | 3 | docstrings |
| `base/timing.jl` | 44 | 12 | 82 | foreign calls (`ccall`, `@ccall`, `cglobal`, `llvmcall`) |
| `base/toml/parser.jl` | 96 | 43 | 3 | `using`, `import`, `export`, `public` |
| `base/toml/printer.jl` | 35 | 14 | 3 | `using`, `import`, `export`, `public` |
| `base/toml/toml.jl` | 4 | 2 | 3 | docstrings |
| `base/traits.jl` | 27 | 27 | — | loads |
| `base/tuple.jl` | 153 | 122 | 3 | `using`, `import`, `export`, `public` |
| `base/twiceprecision.jl` | 115 | 54 | 9 | docstrings |
| `base/util.jl` | 45 | 13 | 33 | indexed assignment (`a[i] = x`) |
| `base/uuid.jl` | 20 | 14 | 34 | methods of another module's function (`Base.f(x) = …`) |
| `base/version.jl` | 102 | 71 | 123 | methods of another module's function (`Base.f(x) = …`) |
| `base/views.jl` | 11 | 6 | 20 | annotation macros (`@inline`, `@inbounds`, `@_*_meta`, …) |
| `base/weakdict.jl` | 78 | 31 | 13 | docstrings |

## Regenerating the tables

The scripts are tools now (#2541): [`tools/julia/inventory_split.jl`](../../tools/julia/inventory_split.jl)
(the statements and their forms), [`tools/julia/inventory_split_test.jl`](../../tools/julia/inventory_split_test.jl)
(the detectors' cases) and [`tools/python/inventory.py`](../../tools/python/inventory.py) (the measurement,
the gaps with their issues, the lifted gaps and the tables), tested by `inventory_test.py`. From the
repository's root, with the reference Julia's source in a checkout of JuliaLang/julia at `~/git/julia`:

```sh
bazel build //crates/verne/lower/driver:lower_driver_unproved \
  //crates/verne/syntax/driver:syntax_driver_unproved
# base/ at the reference Julia's commit, the detectors' cases (`ok N`), the split, then each
# statement lowered as Base's code (10 minutes on a quiet machine, an hour under load), all under
# the memory gate
python3 tools/python/inventory.py all base
# every table on this page, and the diagnostics: unclassified statements, the detector check, the lifted check
python3 tools/python/inventory.py analyze base
```

After both roots are measured, `python3 tools/python/inventory.py coverage base stdlib` writes
`docs/design/inventory-coverage.json`, the per-file export the trajectory console's coverage map
reads (`trajectory.py --coverage`). After a change to the detectors alone, `measure ROOT --reuse`
keeps the outcomes and reads the forms again.

`ir T base` needs #2519's lower driver; before it, the driver ignores the word and lowers as
`Main`. `inventory.py all stdlib` measures [the stdlib packages](stdlib-inventory.md) the same way.
The gap table's issue column is `inventory.py`'s `ISSUES`, and `LIFTED` holds the gaps whose forms
lower now. `inventory_split.jl`'s list of module names is the module tree of Julia 1.14's Base,
`Core` included. A call through any other dotted name counts as a call of a computed callee.
