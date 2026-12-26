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
decided by `analyze.py`'s lifted check: no stopped statement holds the gap alone (at most 2, each read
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
   bodies, by Julia's own `JuliaSyntax` (`split.jl`). Each statement is sent, in source order,
   through one session of Verne's lower driver per file (`ir`, which lowers a statement with the
   globals defined so far and then runs it). A statement *lowers* when neither its top-level code
   nor any method body it defines holds an `unreachable`. No statement gave a lowering error, an
   empty result or a timeout.
2. **Why the rest stop.** Each statement's syntax is scanned for forms that probes of the driver
   showed are refused. `split.jl` lists the forms in reading order, and `analyze.py` maps each to
   its gap. A stopped statement's gaps are the gaps of its forms; its *first* gap is the first one
   met. The detectors were refined until every refused statement but 10 has one. As a check from
   the other side, no detector fired on a statement that lowered, except `ccall` (counted on
   purpose, above) and three statements. A gap lowering has since lifted fires on many that lower:
   the lifted check (`analyze.py`) prints, for each gap, the stopped statements that hold it, those
   that hold it alone, and the statements that lower holding it, and a gap is lifted (`LIFTED`) when
   the second is near none and the third is large.

   Two detectors were added on 2026-12-26 (#2522), each checked by `split_test.jl`: a destructured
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
   (#2521; `split.jl` marked `head:>:` already, and `analyze.py` mapped it to no gap); and a curly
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

The scripts are not committed as tools (#1992's scope). They are reproduced below. Save the four
of them in a directory `$D`, then run, from the repository's root:

```sh
D=/path/to/inventory          # holds split.jl, split_test.jl, measure.py and analyze.py
REF=31c5bbd047                # Julia 1.14.0-rc1, in a checkout of JuliaLang/julia at ~/git/julia
git -C ~/git/julia archive $REF base | tar -x -C $D
bazel build //crates/verne/lower/driver:lower_driver_unproved \
  //crates/verne/syntax/driver:syntax_driver_unproved
cp bazel-bin/crates/verne/lower/driver/lower_driver_unproved \
  bazel-bin/crates/verne/syntax/driver/syntax_driver_unproved $D/
# the detectors' cases (prints `ok N`), then the statements and their forms, under Julia 1.14 and the memory gate
tools/shell/probe.sh --mem 1G tools/shell/julia_probe.sh $D/split_test.jl $D/split.jl
tools/shell/probe.sh --mem 2G tools/shell/julia_probe.sh $D/split.jl $D/base > $D/stmts.tsv
# lower each statement (about 10 minutes)
python3 $D/measure.py $D $PWD/tools/shell/probe.sh base
# every table on this page
python3 $D/analyze.py $D
```

`analyze.py` prints the summary counts, the gap table, the greedy order, the file table, the
unclassified statements, the detector check, the shortest examples of each gap, and the lifted check
(each gap's stopped statements, those it alone stops, and the statements that lower holding it). To fill the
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
        # a docstring of a bare signature, `"…" f(::Type{<:T})`, documents methods: the signature is
        # not evaluated, so its forms are not marked (#2532)
        n == "@doc" && length(x.args) == 4 && is_sig(x.args[4]) && return walk(x.args[3], out)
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
    if h == :(=) && x.args[1] isa Expr && has_ref_target(x.args[1])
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
    # a type expression outside a signature: a bounded curly, `Vector{<:T}`, or `where` (#2450, #2532)
    h == :curly && any(a -> a isa Expr && a.head in (:<:, :>:) && length(a.args) == 1, x.args[2:end]) && push!(out, "expr:curly-bound")
    h == :where && push!(out, "expr:where")
    push!(out, "head:$h")
    foreach(a -> walk(a, out), x.args)
end

# An assignment's target is indexed: `a[i] = …`, or a `:ref` among a tuple's targets, nested tuples
# too: `a[i], a[j] = a[j], a[i]` (#2522).
has_ref_target(t) = t isa Expr && (t.head == :ref || (t.head == :tuple && any(has_ref_target, t.args)))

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
    if p.head == :...
        # a Vararg of a curly, `i::Union{Integer, CartesianIndex}...` (#1048, #2532)
        q = p.args[1]
        q isa Expr && q.head == :(::) && q.args[end] isa Expr && q.args[end].head == :curly && push!(out, pre * ":vararg-curly")
        return ptype(q, out, pre)
    end
    p.head == :kw && return ptype(p.args[1], out, pre)
    if p.head == :macrocall
        push!(out, "macro:" * String(name_of(p.args[1])))
        return ptype(p.args[end], out, pre)
    end
    p.head == :(::) || (push!(out, "sig:pattern"); return)
    length(p.args) == 1 && push!(out, "sig:anon")
    # a destructured parameter with a type, `(_, len, _)::Tuple{…}` (#2522)
    length(p.args) == 2 && p.args[1] isa Expr && p.args[1].head == :tuple && push!(out, "sig:pattern")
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

<details><summary><code>split_test.jl</code>: the detectors' cases</summary>

```julia
# Run split.jl over one statement a case, and check the forms it marks: each case lists tokens that must
# be marked and tokens that must not. Prints each failing case, then `ok N` or `FAILED k of N`.
#     tools/shell/probe.sh --mem 1G tools/shell/julia_probe.sh $D/split_test.jl $D/split.jl
const SPLIT = abspath(ARGS[1])

const CASES = [
    # destructured parameters (#2079), with a type too (#2522), also under `...` and as a default
    ("f((a, b)) = a", ["sig:pattern"], String[]),
    ("mid(x, (_, len, _)::Tuple{Int,Int,Int}) = len", ["sig:pattern"], String[]),
    ("f((a, b)::Tuple{Int,Int}...) = a", ["sig:pattern"], String[]),
    ("f((a, b)::Tuple{Int,Int} = (1, 2)) = a", ["sig:pattern"], String[]),
    ("f(x::Tuple{Int,Int}) = x", String[], ["sig:pattern"]),
    ("f(::Tuple{Int,Int}) = 1", ["sig:anon"], ["sig:pattern"]),
    # indexed assignment (#2090): a target, or a `:ref` among a tuple's targets (#2522), nested too
    ("a[i] = x", ["assign:index"], String[]),
    ("a[i] += x", ["assign:index"], String[]),
    ("v[i], v[j] = v[j], v[i]", ["assign:index"], String[]),
    ("@inbounds v[i], v[j] = v[j], v[i]", ["assign:index", "macro:@inbounds"], String[]),
    ("a, (b, c[k]) = x", ["assign:index"], String[]),
    ("function swap!(v, i, j)\n    v[i], v[j] = v[j], v[i]\n    v\nend", ["assign:index"], String[]),
    ("a, b = b, a", String[], ["assign:index"]),
    ("x = a[i]", String[], ["assign:index"]),
    ("x = (a[i], b)", String[], ["assign:index"]),
    # a Vararg of a curly (#1048, #2532), under a macro too; a plain Vararg or a curly without `...` is not one
    ("f(i::Union{Integer, Int}...) = 1", ["sig:vararg-curly"], String[]),
    ("f(a, i::Tuple{Int}...) = a", ["sig:vararg-curly"], String[]),
    ("f(@nospecialize(i::Type{Int}...)) = 1", ["sig:vararg-curly", "macro:@nospecialize"], String[]),
    ("f(i::Int...) = 1", String[], ["sig:vararg-curly"]),
    ("f(i::Union{Int, Bool}) = 1", String[], ["sig:vararg-curly"]),
    # `a >: T` (#2521) is marked by its head
    ("g(a) = a >: Int", ["head:>:"], String[]),
    ("g(a) = a <: Int", String[], ["head:>:"]),
    # a bounded curly or `where` as an expression (#2450, #2532), in a body, at top, nested, as `>:` too
    ("f(v) = isa(v, AbstractArray{<:AbstractDict})", ["expr:curly-bound"], String[]),
    ("const R = Union{Integer, Vector{<:Integer}}", ["expr:curly-bound"], String[]),
    ("f() = Vector{>:Int}", ["expr:curly-bound"], String[]),
    ("U = Vector{T} where T", ["expr:where"], String[]),
    # … but not in a signature, nor a curly's own parameter bound, nor a plain curly
    ("f(x::Vector{<:Integer}) = x", ["sig:ptype-curly"], ["expr:curly-bound"]),
    ("f(x::T) where {T<:Integer} = x", ["sig:where"], ["expr:where", "expr:curly-bound"]),
    ("f(x)::Vector{<:Integer} = x", ["sig:rettype"], ["expr:curly-bound"]),
    ("abstract type A{T<:Integer} end", ["abstract:param"], ["expr:curly-bound"]),
    ("f() = Vector{Int}", String[], ["expr:curly-bound", "expr:where"]),
    # a docstring of a bare signature documents methods: its signature's forms are not marked (#2532);
    # a documented definition's are
    ("\"doc\"\nf(::Type{<:Integer}, x::T...)", ["macro:@doc"], ["expr:curly-bound", "head:::", "head:..."]),
    ("\"doc\"\nf() = Vector{<:Integer}", ["macro:@doc", "expr:curly-bound"], String[]),
]

dir = mktempdir()
root = joinpath(dir, "base")
mkpath(root)
write(joinpath(root, "cases.jl"), join(first.(CASES), "\n\n") * "\n")
out = joinpath(dir, "stmts.tsv")
empty!(ARGS); push!(ARGS, root)
open(out, "w") do io
    redirect_stdout(() -> Base.include(Module(), SPLIT), io)
end
lines = readlines(out)
length(lines) == length(CASES) || error("split.jl gave $(length(lines)) statements for $(length(CASES)) cases")
bad = 0
for ((src, want, not), l) in zip(CASES, lines)
    got = split(split(l, '\t')[7])
    missing = setdiff(want, got)
    extra = intersect(not, got)
    isempty(missing) && isempty(extra) && continue
    global bad += 1
    println("FAIL ", repr(src), ": missing ", missing, ", marked ", extra, "; got ", join(got, " "))
end
println(bad == 0 ? "ok $(length(CASES))" : "FAILED $bad of $(length(CASES))")
bad == 0 || exit(1)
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
MOD = f" {sys.argv[3]}" if len(sys.argv) > 3 else ""  # `base`: lowered as Base's own code (#2449)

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
    lines = "".join(f"ir {text[int(r[4]):int(r[4]) + int(r[5])].hex()}{MOD}\n" for r in todo)
    got = run(LOWER, lines, 300) if todo else []
    if got is None or len(got) != len(todo):
        got = []
        for r in todo:
            g = run(LOWER, f"ir {text[int(r[4]):int(r[4]) + int(r[5])].hex()}{MOD}\n", 60)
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
        "sig:vararg-curly": "a Vararg of a curly in a signature (`f(xs::Union{…}...)`)",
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
        "head:>:": "supertype tests (`a >: T`)",
        "expr:curly-bound": "bounded curlies and `where` as expressions (`Vector{<:T}`, `A{T} where T`)",
        "expr:where": "bounded curlies and `where` as expressions (`Vector{<:T}`, `A{T} where T`)",
    }
    return table.get(tok)


# Gaps whose forms lower now: no statement the measurement stops holds one of them alone, and many
# that lower hold one (the "lifted check" section prints both counts for every gap). A lifted gap is no
# longer charged to the statements that hold it; what else stops them is. Decided on 2026-12-26 (#2089):
LIFTED = {
    "calls of a parametric type (`Vector{T}(…)`)",   # #1659's computed callees (#2089)
    "calls of a computed callee (`typeof(x)(…)`)",   # #1659
    "unnamed parameters (`::Type{T}`)",              # #2078
    "calls through a module path (`Base.f(x)`)",     # #2351's `Base.f(args…)`
    "callable objects (`(f::F)(x) = …`)",            # #1850
    "inner constructors",                            # #1700
    "`do` blocks",                                   # #1660
}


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
        if g and g not in gaps and g not in LIFTED:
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
    raw = []
    for t in toks:
        g = gap_of(t)
        if g and g not in raw:
            raw.append(g)
    rows[-1]["raw"] = raw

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

print("\n## lifted check: gap | statements it stops | statements it alone stops | statements that lower holding it | lifted")
stops = collections.Counter(g for r in rows if not r["ok"] for g in r["raw"])
alone = collections.Counter(r["raw"][0] for r in rows if not r["ok"] and len(r["raw"]) == 1)
held = collections.Counter(g for r in rows if r["ok"] for g in r["raw"])
for g, n in stops.most_common():
    print(f"| {g} | {n} | {alone[g]} | {held[g]} | {'yes' if g in LIFTED else ''} |")
```

</details>
