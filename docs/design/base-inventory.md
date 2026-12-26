# The Base inventory: how far Julia 1.14's `base/` gets through Verne

The issue is #1992, under M11 (#30). This page measures each of the 200 `.jl` files under `base/`
of the reference Julia, 1.14.0-rc1 (commit `31c5bbd047`): does it parse, which of its top-level
statements lower, and what stops the rest. It feeds the horizon goal of loading upstream Base, and
the feature order review (#2019). It is a measurement, not a plan: it ranks the gaps by how much of
Base each one stops, and names the issue that would lift each.

Measured on 2026-12-26 with Verne at `4c4a8de4` (regenerated for #2089; first measured on
2026-12-25 at `40a7b86f`, when 3,332 statements lowered). The numbers change as lowering grows; the
[commands below](#regenerating-the-tables) regenerate every table, and
[what changed](#since-the-first-measurement) compares the two.

Gap 3's row (`x::T`) in the two gap tables was measured again on 2026-12-26, when #2080 made `x::T`
a type assertion and typed locals convert (main at `4c4a8de4`, with #2351's typed-declaration node):
it stops 1,033 statements (1,381 before), 78 of them first (260 before), in 149 files. Most of what is
left are typed globals (`stdin::IO = devnull`, #2351) and statements that other gaps stop too. The
other rows, the greedy order and the summary are still `40a7b86f`'s; at that later commit 6,597 of
the 13,273 statements lower, so a full regeneration is due.

Since #2449 (2026-12-26), the statements are lowered as `Base`'s own code (`ir T base`, the third
argument of `measure.py`), as Julia lowers `base/`: Base's annotation macros written bare
(`@propagate_inbounds`, `@constprop`, `@assume_effects`, `@_*_meta`) resolve, and the effects' hints are
`meta` statements. Measured both ways at #2449's layer 2 (main at `0bdff4f1` with it): lowered as
`Main`, 7,823 of the 13,273 statements lower; as `Base`, 8,018 (195 more). Gap 4's row (annotation
macros) falls from 1,023 statements stopped to 832, from 546 stopped first to 411, and from 88 stopped
by it alone to 10. Those 10 hold only exported annotation macros or Base's bare ones, and each stops on
a form with no detector here: a destructured parameter (`(_, len, _)::Tuple{…}`), indexed assignment under
`@inbounds`, which the `a[i] = x` detector (#2090) doesn't see there (`@inbounds a[k,i], a[k,j] = …`),
a vararg typed by a curly (`i::Union{Integer, CartesianIndex}...`), `a >: T` as a call, and
`@invokelatest`. The rest of the tables are not yet regenerated with it.

## Summary

- **Parse.** All 200 files parse with no error, through Verne's syntax driver (`validate` of the
  whole file). No parse bug to file.
- **Lower.** Of the 13,273 top-level statements, 6,318 (48%) lower with no refused part, up from
  3,332 (25%) a day earlier. The other 6,955 stop in lowering. 4 files lower in full (`ctypes.jl`,
  `docs/intrinsicsdocs.jl`, `download.jl`, `special/rem_pio2.jl`); 22 files lower nothing, and 78
  lower half or more. 191 of the statements that lower are `include("…")` calls, which lower as
  calls but load nothing here. 331 more lower but hold a `ccall` (see the notes below the gap
  table), and count as stopped.
- **Run.** Not measured: running Base is outside #1992's scope. Each file's statements do run in
  order inside the driver, so that later statements see the globals earlier ones define, but their
  results aren't checked.
- **Where files stop.** A file's first stop is its first statement, in source order, that doesn't
  lower. Docstrings are the first stop of 59 files; `using`/`import`, modules and `const` are the
  first stop of 75 more.
- **Lifted.** Seven gaps of the first measurement now lower: calls of a parametric type and of a
  computed callee (#1659), unnamed parameters, calls through a module path, callable objects, inner
  constructors and `do` blocks. No statement stops on one of them alone, and hundreds that lower
  hold one ([since the first measurement](#since-the-first-measurement)). They are no longer charged
  to the statements that hold them.

### The ten gaps that stop the most files

A gap *stops* a file when some statement of the file needs it: the file can't load in full until
the gap is lifted. "Statements it stops first" counts the statements in which this gap is the first
one met in reading order. The full table is [below](#every-gap).

| # | Gap | Files it stops | Statements it stops | Statements it stops first | Files it stops first | Issue |
|---:|---|---:|---:|---:|---:|---|
| 1 | parametric types in a signature (`x::Vector{T}`) | 158 | 2192 | 863 | 14 | #2088 |
| 2 | docstrings | 155 | 1077 | 1033 | 59 | #2076 |
| 3 | type assertions and typed declarations (`x::T`) | 153 | 1312 | 283 | 1 | #2080 |
| 4 | annotation macros (`@inline`, `@inbounds`, `@_*_meta`, …) | 135 | 1286 | 736 | 5 | #2077 |
| 5 | methods with `where` (static parameters) | 126 | 1836 | 1447 | 14 | #1519 |
| 6 | splatting in calls (`f(xs...)`) | 126 | 1037 | 273 | 2 | #2084 |
| 7 | other macro calls | 126 | 720 | 225 | 0 | #1448 |
| 8 | indexed assignment (`a[i] = x`) | 103 | 458 | 70 | 2 | #2090 |
| 9 | keyword methods | 91 | 553 | 264 | 2 | #1851 |
| 10 | `const` globals | 88 | 213 | 114 | 10 | #1867 |

Lifting gaps greedily, each step taking the gap that makes the most statements lower in full
(every gap they hold lifted):

| Step | Gap lifted | Statements it frees | Statements that lower, of 13,273 | Files that lower in full, of 200 |
|---:|---|---:|---:|---:|
| 1 | parametric types in a signature (`x::Vector{T}`) | 546 | 6,864 | 5 |
| 2 | methods with `where` (static parameters) | 824 | 7,688 | 5 |
| 3 | splatting in calls (`f(xs...)`) | 347 | 8,035 | 6 |
| 4 | annotation macros (`@inline`, `@inbounds`, `@_*_meta`, …) | 493 | 8,528 | 7 |
| 5 | type assertions and typed declarations (`x::T`) | 429 | 8,957 | 7 |

Five gaps take lowering from 48% to 67% of Base's statements, but whole files come much later:
only 19 files load in full after ten gaps, and 184 after all 34. Most files hold a long tail of rarer
forms.

### The gaps that stop the most statements alone

A statement that holds one gap and no other stops on that gap alone: lifting the gap frees it at
once. "In all" counts every stopped statement that holds the gap. Lifted gaps aren't listed
([since the first measurement](#since-the-first-measurement)).

| # | Gap | Statements it stops alone | Statements it stops in all | Issue |
|---:|---|---:|---:|---|
| 1 | parametric types in a signature (`x::Vector{T}`) | 304 | 2192 | #2088 |
| 2 | splatting in calls (`f(xs...)`) | 199 | 1037 | #2084 |
| 3 | `using`, `import`, `export`, `public` | 196 | 249 | #1998 (survey) |
| 4 | type assertions and typed declarations (`x::T`) | 194 | 1312 | #2080 |
| 5 | foreign calls (`ccall`, `@ccall`, `cglobal`, `llvmcall`) | 185 | 688 | #2083 |
| 6 | methods with `where` (static parameters) | 171 | 1836 | #1519 |
| 7 | methods of another module's function (`Base.f(x) = …`) | 103 | 316 | #2082 |
| 8 | other macro calls | 94 | 720 | #1448 |
| 9 | annotation macros (`@inline`, `@inbounds`, `@_*_meta`, …) | 88 | 1286 | #2077 |
| 10 | macro definitions | 47 | 198 | #1448 |
| 11 | parametric types (`struct S{T}`, `abstract type A{T}`) | 46 | 218 | #1702 |
| 12 | indexed assignment (`a[i] = x`) | 39 | 458 | #2090 |
| 13 | `try` | 39 | 240 | #2091 |
| 14 | qualified types in a signature (`x::Base.T`) | 39 | 122 | #2081 |
| 15 | return types (`f(x)::T`) | 31 | 107 | #2085 |
| 16 | docstrings | 24 | 1077 | #2076 |
| 17 | keyword methods | 16 | 553 | #1851 |
| 18 | `const` globals | 15 | 213 | #1867 |
| 19 | computed types in a signature (`x::typeof(f)`) | 12 | 193 | #2088 |
| 20 | comprehensions and generators | 11 | 163 | #1996 (survey) |
| 21 | closures that capture variables | 10 | 279 | #1658 |
| 22 | array literals | 10 | 103 | #1996 (survey) |
| 23 | `primitive type` | 10 | 15 | #1445 |
| 24 | quoted code (`:(…)`, `quote`) | 8 | 292 | #1447 |
| 25 | constructors with parameters (`T{S}(x) = …`) | 8 | 201 | #1237 |
| 26 | string macros (`r"…"`, `big"…"`, …) | 8 | 132 | #1448 |
| 27 | `Float32` and `Float16` literals | 8 | 82 | #1523 |
| 28 | broadcast calls and assignments (`f.(x)`, `x .= y`) | 4 | 61 | #2093 |
| 29 | modules | 4 | 57 | #1998 (survey) |
| 30 | destructuring parameters (`f((a, b)) = …`) | 4 | 32 | #2079 |
| 31 | a Vararg of a curly in a signature (`f(xs::Union{…}...)`) | 3 | 59 | #1048 |
| 32 | `@eval` (code generation) | 2 | 163 | #1447 |
| 33 | named tuples | 2 | 63 | #2044 |
| 34 | supertype tests (`a >: T`) | 2 | 9 | #2521 |
| 35 | other method names | 0 | 84 | #1447 |
| 36 | bounded curlies and `where` as expressions (`Vector{<:T}`, `A{T} where T`) | 0 | 52 | #2450 |
| 37 | `@generated` functions | 0 | 22 | #2092 |

## Every gap

Ordered by the files each stops. "Files it stops first" counts the files whose first stop is this
gap. "(survey)" marks a needs-survey issue, which files the tasks for its area. The issues numbered
from #2076 up were filed by this inventory.

| # | Gap | Files it stops | Statements it stops | Statements it stops first | Files it stops first | Issue |
|---:|---|---:|---:|---:|---:|---|
| 1 | parametric types in a signature (`x::Vector{T}`) | 158 | 2192 | 863 | 14 | #2088 |
| 2 | docstrings | 155 | 1077 | 1033 | 59 | #2076 |
| 3 | type assertions and typed declarations (`x::T`) | 153 | 1312 | 283 | 1 | #2080 |
| 4 | annotation macros (`@inline`, `@inbounds`, `@_*_meta`, …) | 135 | 1286 | 736 | 5 | #2077 |
| 5 | methods with `where` (static parameters) | 126 | 1836 | 1447 | 14 | #1519 |
| 6 | splatting in calls (`f(xs...)`) | 126 | 1037 | 273 | 2 | #2084 |
| 7 | other macro calls | 126 | 720 | 225 | 0 | #1448 |
| 8 | indexed assignment (`a[i] = x`) | 103 | 458 | 70 | 2 | #2090 |
| 9 | keyword methods | 91 | 553 | 264 | 2 | #1851 |
| 10 | `const` globals | 88 | 213 | 114 | 10 | #1867 |
| 11 | closures that capture variables | 83 | 279 | 59 | 0 | #1658 |
| 12 | `using`, `import`, `export`, `public` | 83 | 249 | 200 | 33 | #1998 (survey) |
| 13 | foreign calls (`ccall`, `@ccall`, `cglobal`, `llvmcall`) | 81 | 688 | 292 | 4 | #2083 |
| 14 | quoted code (`:(…)`, `quote`) | 81 | 292 | 46 | 0 | #1447 |
| 15 | parametric types (`struct S{T}`, `abstract type A{T}`) | 73 | 218 | 71 | 5 | #1702 |
| 16 | comprehensions and generators | 61 | 163 | 26 | 0 | #1996 (survey) |
| 17 | macro definitions | 55 | 198 | 79 | 0 | #1448 |
| 18 | methods of another module's function (`Base.f(x) = …`) | 54 | 316 | 207 | 2 | #2082 |
| 19 | `try` | 51 | 240 | 81 | 2 | #2091 |
| 20 | constructors with parameters (`T{S}(x) = …`) | 51 | 201 | 16 | 0 | #1237 |
| 21 | modules | 51 | 57 | 43 | 32 | #1998 (survey) |
| 22 | computed types in a signature (`x::typeof(f)`) | 48 | 193 | 100 | 0 | #2088 |
| 23 | `@eval` (code generation) | 48 | 163 | 134 | 2 | #1447 |
| 24 | array literals | 46 | 103 | 25 | 0 | #1996 (survey) |
| 25 | qualified types in a signature (`x::Base.T`) | 35 | 122 | 80 | 1 | #2081 |
| 26 | string macros (`r"…"`, `big"…"`, …) | 34 | 132 | 17 | 1 | #1448 |
| 27 | other method names | 29 | 84 | 0 | 0 | #1447 |
| 28 | bounded curlies and `where` as expressions (`Vector{<:T}`, `A{T} where T`) | 26 | 52 | 2 | 0 | #2450 |
| 29 | return types (`f(x)::T`) | 25 | 107 | 76 | 1 | #2085 |
| 30 | broadcast calls and assignments (`f.(x)`, `x .= y`) | 25 | 61 | 9 | 0 | #2093 |
| 31 | named tuples | 19 | 63 | 3 | 0 | #2044 |
| 32 | a Vararg of a curly in a signature (`f(xs::Union{…}...)`) | 19 | 59 | 11 | 0 | #1048 |
| 33 | destructuring parameters (`f((a, b)) = …`) | 13 | 32 | 8 | 0 | #2079 |
| 34 | unclassified | 9 | 10 | 10 | 0 | — |
| 35 | `Float32` and `Float16` literals | 8 | 82 | 39 | 3 | #1523 |
| 36 | `@generated` functions | 7 | 22 | 11 | 0 | #2092 |
| 37 | `primitive type` | 4 | 15 | 10 | 0 | #1445 |
| 38 | supertype tests (`a >: T`) | 4 | 9 | 2 | 1 | #2521 |

Notes on some rows:

- **Foreign calls.** `ccall(…)` lowers today, but as a call of a global named `ccall` (#2083), not
  as Julia's `foreigncall`. Such statements count as stopped: 331 of them would lower otherwise.
- **Qualified types in a signature** (`x::Base.T`) are still #2081's, though calls through a module
  path (`Base.f(x)`) are lifted.
- **Other method names** are names written by interpolation inside `@eval` (`$f(x) = …`). The gap
  never stops a statement first: `@eval` always comes before it.
- **Unclassified.** 10 statements are refused but hold no form a detector names, or only lifted
  ones: `abstract type AbstractTerminal <: Base.AbstractPipe` (a supertype through a module path);
  four whose refused part this method doesn't find (`asyncmap.jl:325`, `binaryplatforms.jl:222`,
  `gmp.jl:159`, `pair.jl:44`); and five that hold only lifted forms, so that something else in each
  is refused: `boot.jl:1195` and `:1196` (callable-object methods), `docs/core.jl:7` (an inner
  constructor), `errorshow.jl:1227` and `stat.jl:208`. Seven more were unclassified until #2532's
  detectors: the Vararg of a curly (`bitarray.jl:1878`, `multidimensional.jl:89`,
  `reshapedarray.jl:115`, `tuple.jl:428`), `>:` (`missing.jl:41`, `some.jl:27`) and `where` as an
  expression (`essentials.jl:513`).

### The greedy order in full

| Step | Gap lifted | Statements it frees | Statements that lower, of 13,273 | Files that lower in full, of 200 |
|---:|---|---:|---:|---:|
| 1 | parametric types in a signature (`x::Vector{T}`) | 546 | 6,864 | 5 |
| 2 | methods with `where` (static parameters) | 824 | 7,688 | 5 |
| 3 | splatting in calls (`f(xs...)`) | 347 | 8,035 | 6 |
| 4 | annotation macros (`@inline`, `@inbounds`, `@_*_meta`, …) | 493 | 8,528 | 7 |
| 5 | type assertions and typed declarations (`x::T`) | 429 | 8,957 | 7 |
| 6 | foreign calls (`ccall`, `@ccall`, `cglobal`, `llvmcall`) | 351 | 9,308 | 9 |
| 7 | docstrings | 374 | 9,682 | 11 |
| 8 | keyword methods | 368 | 10,050 | 13 |
| 9 | other macro calls | 380 | 10,430 | 15 |
| 10 | indexed assignment (`a[i] = x`) | 274 | 10,704 | 19 |
| 11 | methods of another module's function (`Base.f(x) = …`) | 234 | 10,938 | 19 |
| 12 | `using`, `import`, `export`, `public` | 199 | 11,137 | 23 |
| 13 | closures that capture variables | 190 | 11,327 | 23 |
| 14 | `try` | 188 | 11,515 | 24 |
| 15 | computed types in a signature (`x::typeof(f)`) | 149 | 11,664 | 25 |
| 16 | constructors with parameters (`T{S}(x) = …`) | 141 | 11,805 | 26 |
| 17 | parametric types (`struct S{T}`, `abstract type A{T}`) | 151 | 11,956 | 38 |
| 18 | `const` globals | 118 | 12,074 | 45 |
| 19 | string macros (`r"…"`, `big"…"`, …) | 117 | 12,191 | 46 |
| 20 | qualified types in a signature (`x::Base.T`) | 113 | 12,304 | 50 |
| 21 | macro definitions | 110 | 12,414 | 52 |
| 22 | comprehensions and generators | 105 | 12,519 | 60 |
| 23 | quoted code (`:(…)`, `quote`) | 107 | 12,626 | 67 |
| 24 | return types (`f(x)::T`) | 103 | 12,729 | 74 |
| 25 | `Float32` and `Float16` literals | 79 | 12,808 | 78 |
| 26 | array literals | 78 | 12,886 | 91 |
| 27 | `@eval` (code generation) | 77 | 12,963 | 98 |
| 28 | other method names | 71 | 13,034 | 109 |
| 29 | named tuples | 55 | 13,089 | 116 |
| 30 | broadcast calls and assignments (`f.(x)`, `x .= y`) | 54 | 13,143 | 126 |
| 31 | modules | 52 | 13,195 | 166 |
| 32 | destructuring parameters (`f((a, b)) = …`) | 24 | 13,219 | 175 |
| 33 | `@generated` functions | 22 | 13,241 | 181 |
| 34 | `primitive type` | 15 | 13,256 | 184 |

### Since the first measurement

Between `40a7b86f` (2026-12-25) and `4c4a8de4` (2026-12-26) the statements that lower went from
3,332 to 6,318, and the files that lower in full from none to 4. Seven gaps are now lifted, each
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
   through one session of Verne's lower driver per file (`ir`, which lowers a statement with the
   globals defined so far and then runs it). A statement *lowers* when neither its top-level code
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
   `Base`, where both rows were as before), destructuring parameters stop 32 statements (24 before)
   in 13 files (10), 8 of them first (6), and indexed assignment stops 458 (447); 3 of the 19 are
   `module` statements. Neither stops a new statement alone: each holds another gap too, an
   annotation macro in all but three. Lowering as `Base`, 7 of them had held annotation macros and
   nothing else that a detector saw (multidimensional.jl:712–713, combinatorics.jl:104 and 115, and
   sort.jl:1227, 2408 and 2434), so of the 10 statements that annotation macros stopped alone there (#2449), 3
   are left: multidimensional.jl:1641, promotion.jl:202 and toml/printer.jl:266. Neither detector fires on a statement that lowers. The gap tables' rows for the two gaps
   give these counts; the rest of the tables are as before.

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
| `Base.jl` | 180 | 138 | 10 | `@eval` (code generation) |
| `Base_compiler.jl` | 144 | 108 | 3 | modules |
| `Enums.jl` | 23 | 3 | 3 | modules |
| `Terminals.jl` | 65 | 44 | 3 | modules |
| `abstractarray.jl` | 492 | 220 | 16 | methods with `where` (static parameters) |
| `abstractarraymath.jl` | 55 | 31 | 7 | parametric types in a signature (`x::Vector{T}`) |
| `abstractdict.jl` | 78 | 40 | 48 | parametric types (`struct S{T}`, `abstract type A{T}`) |
| `abstractset.jl` | 75 | 57 | 3 | methods with `where` (static parameters) |
| `accumulate.jl` | 27 | 8 | 7 | methods with `where` (static parameters) |
| `anyall.jl` | 14 | 6 | 117 | `@eval` (code generation) |
| `array.jl` | 277 | 101 | 17 | docstrings |
| `arraymath.jl` | 23 | 9 | 12 | methods with `where` (static parameters) |
| `arrayshow.jl` | 35 | 15 | 36 | docstrings |
| `asyncevent.jl` | 27 | 8 | 5 | docstrings |
| `asyncmap.jl` | 28 | 14 | 3 | `using`, `import`, `export`, `public` |
| `atomics.jl` | 41 | 21 | 3 | `using`, `import`, `export`, `public` |
| `baseext.jl` | 18 | 4 | 17 | methods with `where` (static parameters) |
| `binaryplatforms.jl` | 88 | 42 | 3 | modules |
| `bitarray.jl` | 194 | 92 | 7 | docstrings |
| `bitset.jl` | 58 | 46 | 13 | `const` globals |
| `bool.jl` | 42 | 36 | 3 | `using`, `import`, `export`, `public` |
| `boot.jl` | 389 | 256 | 217 | `using`, `import`, `export`, `public` |
| `broadcast.jl` | 1 | 0 | 3 | docstrings |
| `c.jl` | 27 | 7 | 5 | docstrings |
| `cartesian.jl` | 35 | 14 | 3 | modules |
| `channels.jl` | 45 | 18 | 3 | docstrings |
| `char.jl` | 77 | 43 | 3 | `using`, `import`, `export`, `public` |
| `checked.jl` | 1 | 0 | 5 | docstrings |
| `client.jl` | 74 | 47 | 34 | `try` |
| `cmd.jl` | 96 | 67 | 13 | parametric types in a signature (`x::Vector{T}`) |
| `cmem.jl` | 4 | 0 | 3 | docstrings |
| `combinatorics.jl` | 31 | 11 | 5 | `const` globals |
| `complex.jl` | 169 | 96 | 3 | docstrings |
| `condition.jl` | 36 | 29 | 57 | docstrings |
| `coreio.jl` | 23 | 16 | 11 | splatting in calls (`f(xs...)`) |
| `coreir.jl` | 10 | 5 | 3 | methods of another module's function (`Base.f(x) = …`) |
| `cpuid.jl` | 25 | 7 | 3 | modules |
| `ctypes.jl` | 14 | 14 | - | — (lowers in full) |
| `deepcopy.jl` | 14 | 1 | 8 | docstrings |
| `deprecated.jl` | 76 | 24 | 22 | `const` globals |
| `dict.jl` | 109 | 40 | 3 | methods with `where` (static parameters) |
| `div.jl` | 52 | 14 | 127 | parametric types in a signature (`x::Vector{T}`) |
| `docs/Docs.jl` | 1 | 0 | 3 | docstrings |
| `docs/basedocs.jl` | 198 | 130 | 4 | modules |
| `docs/bindings.jl` | 14 | 10 | 3 | type assertions and typed declarations (`x::T`) |
| `docs/core.jl` | 10 | 6 | 3 | modules |
| `docs/intrinsicsdocs.jl` | 29 | 29 | - | — (lowers in full) |
| `docs/utils.jl` | 18 | 2 | 5 | `using`, `import`, `export`, `public` |
| `download.jl` | 4 | 4 | - | — (lowers in full) |
| `env.jl` | 23 | 12 | 3 | `const` globals |
| `error.jl` | 27 | 10 | 42 | docstrings |
| `errorshow.jl` | 111 | 58 | 38 | qualified types in a signature (`x::Base.T`) |
| `essentials.jl` | 156 | 71 | 3 | `using`, `import`, `export`, `public` |
| `experimental.jl` | 1 | 0 | 3 | docstrings |
| `exports.jl` | 2 | 0 | 4 | `using`, `import`, `export`, `public` |
| `expr.jl` | 93 | 33 | 9 | docstrings |
| `fastmath.jl` | 64 | 21 | 26 | modules |
| `file.jl` | 113 | 43 | 5 | `using`, `import`, `export`, `public` |
| `filesystem.jl` | 81 | 50 | 103 | `using`, `import`, `export`, `public` |
| `flfrontend.jl` | 4 | 1 | 5 | parametric types in a signature (`x::Vector{T}`) |
| `float.jl` | 185 | 116 | 5 | `using`, `import`, `export`, `public` |
| `floatfuncs.jl` | 66 | 42 | 36 | `Float32` and `Float16` literals |
| `gcutils.jl` | 9 | 6 | 93 | methods with `where` (static parameters) |
| `generator.jl` | 34 | 23 | 3 | docstrings |
| `genericmemory.jl` | 53 | 16 | 62 | `using`, `import`, `export`, `public` |
| `gmp.jl` | 241 | 139 | 3 | modules |
| `hamt.jl` | 39 | 16 | 1 | modules |
| `hashing.jl` | 56 | 41 | 44 | annotation macros (`@inline`, `@inbounds`, `@_*_meta`, …) |
| `iddict.jl` | 27 | 8 | 3 | docstrings |
| `idset.jl` | 21 | 12 | 3 | docstrings |
| `indices.jl` | 116 | 68 | 3 | docstrings |
| `initdefs.jl` | 53 | 31 | 5 | docstrings |
| `int.jl` | 199 | 124 | 12 | `const` globals |
| `intfuncs.jl` | 116 | 42 | 5 | docstrings |
| `io.jl` | 155 | 72 | 263 | keyword methods |
| `iobuffer.jl` | 78 | 44 | 33 | parametric types (`struct S{T}`, `abstract type A{T}`) |
| `iostream.jl` | 49 | 7 | 5 | `const` globals |
| `irrationals.jl` | 83 | 39 | 21 | docstrings |
| `iterators.jl` | 1 | 0 | 3 | docstrings |
| `libc.jl` | 71 | 24 | 3 | modules |
| `libdl.jl` | 53 | 26 | 3 | modules |
| `libuv.jl` | 47 | 24 | 8 | foreign calls (`ccall`, `@ccall`, `cglobal`, `llvmcall`) |
| `linked_list.jl` | 22 | 6 | 3 | parametric types (`struct S{T}`, `abstract type A{T}`) |
| `linking.jl` | 38 | 23 | 2 | modules |
| `loading.jl` | 355 | 143 | 8 | foreign calls (`ccall`, `@ccall`, `cglobal`, `llvmcall`) |
| `loading_cache.jl` | 18 | 8 | 30 | `try` |
| `lock.jl` | 63 | 21 | 5 | docstrings |
| `locks-mt.jl` | 12 | 2 | 3 | `using`, `import`, `export`, `public` |
| `logging/ConsoleLogger.jl` | 12 | 5 | 3 | docstrings |
| `logging/logging.jl` | 80 | 46 | 3 | modules |
| `math.jl` | 117 | 71 | 3 | modules |
| `mathconstants.jl` | 1 | 0 | 3 | docstrings |
| `meta.jl` | 1 | 0 | 3 | docstrings |
| `methodshow.jl` | 32 | 13 | 6 | string macros (`r"…"`, `big"…"`, …) |
| `missing.jl` | 91 | 52 | 41 | unclassified |
| `module.jl` | 7 | 5 | 16 | indexed assignment (`a[i] = x`) |
| `mpfr.jl` | 249 | 94 | 3 | modules |
| `multidimensional.jl` | 329 | 97 | 4 | modules |
| `multimedia.jl` | 51 | 28 | 3 | modules |
| `multinverses.jl` | 24 | 10 | 3 | modules |
| `namedtuple.jl` | 85 | 29 | 3 | `using`, `import`, `export`, `public` |
| `ntuple.jl` | 7 | 0 | 5 | docstrings |
| `number.jl` | 63 | 51 | 6 | methods with `where` (static parameters) |
| `opaque_closure.jl` | 5 | 0 | 3 | docstrings |
| `operators.jl` | 146 | 104 | 61 | `using`, `import`, `export`, `public` |
| `optimized_generics.jl` | 3 | 0 | 3 | modules |
| `options.jl` | 11 | 6 | 4 | parametric types in a signature (`x::Vector{T}`) |
| `ordering.jl` | 37 | 20 | 3 | modules |
| `osinfo.jl` | 14 | 11 | 4 | `using`, `import`, `export`, `public` |
| `osutils.jl` | 1 | 0 | 3 | docstrings |
| `pair.jl` | 20 | 13 | 40 | methods with `where` (static parameters) |
| `parse.jl` | 33 | 8 | 37 | keyword methods |
| `parsers/Parsers.jl` | 1 | 0 | 3 | docstrings |
| `parsers/floats.jl` | 36 | 15 | 15 | parametric types in a signature (`x::Vector{T}`) |
| `parsers/ints.jl` | 16 | 8 | 10 | annotation macros (`@inline`, `@inbounds`, `@_*_meta`, …) |
| `partr.jl` | 18 | 4 | 3 | modules |
| `path.jl` | 40 | 14 | 5 | `using`, `import`, `export`, `public` |
| `pcre.jl` | 38 | 13 | 5 | modules |
| `permuteddimsarray.jl` | 35 | 5 | 3 | modules |
| `pkgid.jl` | 8 | 5 | 12 | foreign calls (`ccall`, `@ccall`, `cglobal`, `llvmcall`) |
| `pointer.jl` | 50 | 18 | 23 | methods with `where` (static parameters) |
| `precompilation.jl` | 144 | 57 | 1 | modules |
| `process.jl` | 93 | 49 | 3 | parametric types in a signature (`x::Vector{T}`) |
| `promotion.jl` | 94 | 28 | 21 | annotation macros (`@inline`, `@inbounds`, `@_*_meta`, …) |
| `public.jl` | 1 | 0 | 3 | `using`, `import`, `export`, `public` |
| `range.jl` | 278 | 130 | 3 | splatting in calls (`f(xs...)`) |
| `rational.jl` | 134 | 56 | 3 | docstrings |
| `rawbigfloats.jl` | 22 | 3 | 5 | parametric types in a signature (`x::Vector{T}`) |
| `reduce.jl` | 137 | 52 | 19 | return types (`f(x)::T`) |
| `reducedim.jl` | 103 | 42 | 6 | methods with `where` (static parameters) |
| `reflection.jl` | 60 | 16 | 3 | docstrings |
| `refpointer.jl` | 38 | 10 | 3 | `using`, `import`, `export`, `public` |
| `refvalue.jl` | 7 | 3 | 5 | parametric types (`struct S{T}`, `abstract type A{T}`) |
| `regex.jl` | 81 | 49 | 10 | docstrings |
| `reinterpretarray.jl` | 110 | 16 | 3 | docstrings |
| `reshapedarray.jl` | 125 | 57 | 3 | `using`, `import`, `export`, `public` |
| `rounding.jl` | 74 | 21 | 3 | modules |
| `runtime_internals.jl` | 232 | 105 | 5 | docstrings |
| `ryu/Ryu.jl` | 19 | 10 | 1 | modules |
| `ryu/exp.jl` | 1 | 0 | 1 | methods with `where` (static parameters) |
| `ryu/fixed.jl` | 1 | 0 | 1 | methods with `where` (static parameters) |
| `ryu/shortest.jl` | 2 | 0 | 1 | docstrings |
| `ryu/utils.jl` | 47 | 34 | 44 | docstrings |
| `scopedvalues.jl` | 30 | 10 | 3 | modules |
| `secretbuffer.jl` | 30 | 21 | 3 | docstrings |
| `set.jl` | 101 | 41 | 3 | docstrings |
| `shell.jl` | 17 | 4 | 7 | docstrings |
| `show.jl` | 299 | 170 | 3 | `using`, `import`, `export`, `public` |
| `simdloop.jl` | 13 | 8 | 5 | modules |
| `slicearray.jl` | 23 | 12 | 1 | docstrings |
| `some.jl` | 24 | 13 | 3 | docstrings |
| `sort.jl` | 182 | 74 | 3 | modules |
| `special/cbrt.jl` | 6 | 3 | 38 | docstrings |
| `special/exp.jl` | 80 | 23 | 7 | `Float32` and `Float16` literals |
| `special/hyperbolic.jl` | 35 | 15 | 23 | `Float32` and `Float16` literals |
| `special/log.jl` | 30 | 13 | 11 | `using`, `import`, `export`, `public` |
| `special/pow.jl` | 11 | 4 | 7 | annotation macros (`@inline`, `@inbounds`, `@_*_meta`, …) |
| `special/rem2pi.jl` | 16 | 12 | 14 | parametric types in a signature (`x::Vector{T}`) |
| `special/rem_pio2.jl` | 7 | 7 | - | — (lowers in full) |
| `special/trig.jl` | 173 | 106 | 28 | methods with `where` (static parameters) |
| `stacktraces.jl` | 1 | 0 | 3 | docstrings |
| `stat.jl` | 51 | 32 | 5 | `using`, `import`, `export`, `public` |
| `stream.jl` | 148 | 77 | 3 | `using`, `import`, `export`, `public` |
| `strings/annotated.jl` | 81 | 29 | 6 | docstrings |
| `strings/annotated_io.jl` | 58 | 19 | 5 | parametric types in a signature (`x::Vector{T}`) |
| `strings/basic.jl` | 92 | 36 | 3 | `using`, `import`, `export`, `public` |
| `strings/cstring.jl` | 46 | 23 | 3 | `using`, `import`, `export`, `public` |
| `strings/io.jl` | 43 | 17 | 5 | docstrings |
| `strings/lazy.jl` | 14 | 11 | 1 | docstrings |
| `strings/search.jl` | 62 | 27 | 17 | `const` globals |
| `strings/string.jl` | 71 | 28 | 3 | docstrings |
| `strings/strings.jl` | 8 | 6 | 7 | `using`, `import`, `export`, `public` |
| `strings/stringview.jl` | 47 | 17 | 1 | `const` globals |
| `strings/substring.jl` | 54 | 9 | 49 | docstrings |
| `strings/unicode.jl` | 122 | 79 | 4 | modules |
| `strings/util.jl` | 105 | 41 | 3 | docstrings |
| `subarray.jl` | 158 | 48 | 3 | parametric types (`struct S{T}`, `abstract type A{T}`) |
| `summarysize.jl` | 16 | 4 | 3 | parametric types in a signature (`x::Vector{T}`) |
| `syntax.jl` | 91 | 51 | 3 | `const` globals |
| `sysimg.jl` | 10 | 5 | 6 | `using`, `import`, `export`, `public` |
| `sysinfo.jl` | 47 | 12 | 9 | `using`, `import`, `export`, `public` |
| `task.jl` | 93 | 38 | 5 | methods of another module's function (`Base.f(x) = …`) |
| `terminfo.jl` | 28 | 13 | 8 | docstrings |
| `terminfo_data.jl` | 6 | 2 | 164 | `const` globals |
| `threadcall.jl` | 6 | 2 | 6 | docstrings |
| `threadingconstructs.jl` | 42 | 14 | 3 | `using`, `import`, `export`, `public` |
| `threads.jl` | 1 | 0 | 3 | docstrings |
| `threads_overloads.jl` | 3 | 0 | 3 | docstrings |
| `timing.jl` | 44 | 11 | 82 | foreign calls (`ccall`, `@ccall`, `cglobal`, `llvmcall`) |
| `toml/parser.jl` | 96 | 35 | 3 | `using`, `import`, `export`, `public` |
| `toml/printer.jl` | 35 | 13 | 3 | `using`, `import`, `export`, `public` |
| `toml/toml.jl` | 1 | 0 | 3 | docstrings |
| `traits.jl` | 27 | 17 | 10 | parametric types in a signature (`x::Vector{T}`) |
| `tuple.jl` | 153 | 89 | 3 | `using`, `import`, `export`, `public` |
| `twiceprecision.jl` | 115 | 31 | 9 | docstrings |
| `util.jl` | 45 | 9 | 33 | indexed assignment (`a[i] = x`) |
| `uuid.jl` | 20 | 10 | 12 | parametric types in a signature (`x::Vector{T}`) |
| `version.jl` | 102 | 61 | 94 | parametric types in a signature (`x::Vector{T}`) |
| `views.jl` | 11 | 2 | 20 | annotation macros (`@inline`, `@inbounds`, `@_*_meta`, …) |
| `weakdict.jl` | 78 | 26 | 13 | docstrings |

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
# statement lowered as Base's code (about 10 minutes), all under the memory gate
python3 tools/python/inventory.py all base
# every table on this page, and the diagnostics: unclassified statements, the detector check, the lifted check
python3 tools/python/inventory.py analyze base
```

The gap table's issue column is `inventory.py`'s `ISSUES`, and `LIFTED` holds the gaps whose forms
lower now. `inventory_split.jl`'s list of module names is the module tree of Julia 1.14's Base,
`Core` included. A call through any other dotted name counts as a call of a computed callee.
