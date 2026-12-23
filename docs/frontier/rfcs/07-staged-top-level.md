# RFC 07: A staged top level: expansion is evaluation, and names carry scope layers

> **Verdict: revise.** 2026-12-23, the follow-up's research phase, by reading and probing, with no builds. It
> started at `f3a3039` on `rfc/07`, and read Verne at `1bde1a2` (`main`) and Julia at `v1.14.0-rc1`. It
> settles which world macros run in, and what Verne needs of world age and when. The `Name` build spikes
> are what is left.
> - **Macros run in the world their statement started in.** JuliaLowering reads the world counter once for each
>   statement and runs all its macros there. A macro sees the values an earlier macro of the statement
>   set, and none of its definitions. flisp runs each in the latest world. Verne follows JuliaLowering, for
>   Base's files too: of 17,376 top-level statements, **none depends on flisp's rule** (9,819 of their 9,889 macro
>   calls were expanded, and none moved the world), and Base lowers alike under both.
> - **Verne gets a redefined type wrong today, in two ways.** `println(p)` for an old `p` prints `P(1)`, where
>   Julia prints `@world(P, a:b)(1)` (#773 records this for a `MethodError` only). And an old type's constructor builds
>   the new type. Verne can tell that a type is old from the globals it already keeps. The numbers need ranges.
> - **M10 needs world ranges on globals, before M11 or M12 does.** A top-level `try` that an exception leaves
>   puts back the world it was entered in, so its `catch` reads the old constants, methods and types, until the next
>   `latestworld`. One number for each global, the world its kind or constant last changed in, is enough to answer or
>   refuse, once lowering emits `latestworld` wherever Julia does. M11's `(module, name)` table is where whole
>   partitions belong. M12 then needs nothing new.
> - **`Name`, recounted:** 65 spec lines for the abbreviation (forecast: about 70). The record reaches a third
>   code file and `Lower.antt`, since a signature's type names reach lowering unresolved, always read as `Main`'s.
> - **`infer` needs a global's kind, its value if constant, its declared type, and the caller's world** (RFC 06's
>   question, probed). Verne must keep `x = 1` and `const x = 1` apart in the process.
> - **Three bugs of 1.14's lowering** (#936, #937, #939): Verne would fix each, under ADR 0001. #939, a macro's
>   `global a; a = 1`, comes out right with layers on names, and needs no special case.
> - **SPEC.md now states the program claim** (`9b82921`, `7245646`), in one paragraph with quick fix 01's correction.
>
> **From the review** (2026-12-23, at `7f00e9a`), and still standing: a layer is an identity and not a value
> `{module, escaped}`; the program claim already existed, exact and fuel-bounded, and expansion is one more step of
> `run_one`; `lower` needs no "expand" parameter; `A[1:2, :]` on a `Matrix` reaches no generator, but three
> indices do; and a slice-A-shaped load takes about 1.5 s of CPU, with a define time that grows fourfold for each
> doubling. Evidence for both: [../reviews/07/README.md](../reviews/07/README.md). The review's brief:
> [../reviews/07-staged-top-level.md](../reviews/07-staged-top-level.md).

*Scratch draft, 2026-12-23. Not a decision. Paths without a prefix are under `crates/verne/`, with line numbers at
`1bde1a2`, except in the claims section's second table, which is the review's, at `7f00e9a`. Julia line numbers are at
tag `v1.14.0-rc1`, and what Julia does was seen on 1.14.0-rc1, unless another version is named. Research behind it:
the [base](../research/base.md) report §2.2–2.5, R2, R4, R5, P2, P3, and the [proofeng](../research/proofeng.md)
report P2 item 4. Probes, scripts, outputs and measurements are in [../reviews/07/](../reviews/07/README.md).*

## Context

Verne is Julia 1.14's core, written in Rattle (a verified language that looks like Rust), with specs and
proofs in AnTT. A horizon goal is to load upstream Julia `Base` rather than keep a prelude of its own
(#101).

Milestones involved (`docs/SPEC.md:244-256`):
- **M6 Types:** #740 (`abstract type`, `struct`, `typeof`/`isa`/`<:` as callables) closed on 2026-12-23, and
  every layer of it is on `main`. Nothing here waits for it any more. `Desugar`, `Scopes` and their code haven't
  changed since (`4b500b9` to `1bde1a2`).
- **M7 Functions and dispatch:** methods, defaults and varargs have landed (#656, #739). Closures and
  captured variables, keyword methods and `do` blocks are still open (#26). Closures will add lambda
  scopes and captured-variable analysis to `Scopes`: the most name-heavy code still to come.
- **M8 Heap and arrays:** the collector, `Vector`, `Symbol`. A macro takes and returns `Expr` values, so
  macros need M8.
- **M11 Modules and the CLI:** `module`, `import`, `using`, `const`, `global`, the prelude in Julia, a
  REPL. Modules change globals after resolution (`(module, name)`), not the layer.
- **M10 Exceptions:** `try`, `catch`, `finally`. A `catch` puts an old world back (below).
- **M12 Metaprogramming:** `quote`, `Expr`, `eval`, `macro`, hygiene. Its epic (#31) says "`@generated`
  is out of scope and says so", and lists builtin macros for the prelude (`@assert`, `@show`, `@inbounds`
  as a no-op, `@inline`, `@time`).

Code touched: the lowering specs in `lower/specs/` (`Desugar`, `Scopes`, `Run`), the program driver
`run::run_program`, `ast`'s identifier node, SPEC.md's lowering section, and the process state in
`eval/src/process.rt`.

## Problem

Loading upstream Base needs macros early: the files Julia loads before its compiler (`boot.jl` plus the
`Base_compiler.jl` include closure) contain 1,881 macro calls. Most of them are not code generators: 653
are docstrings, and 1,126 are annotations that Julia's own interpreter reduces to a no-op or to the code they wrap
(`@nospecialize`, `@inline`, the effect macros, `@inbounds`/`@boundscheck`, GC preserves). The other 102
calls, of 11 macros, generate code (`@eval` 49, `@assert` 12, `@isdefined` 11, `@generated` 7, …). M11's
prelude can avoid all of them; upstream Base can't.

Three design questions follow, and they are cheaper to settle before the code they touch grows:

1. **Names.** Hygiene resolves an identifier by `(name, layer)`, as JuliaLowering's `NameKey` does. The
   layer is needed only until scope resolution. After it, a name is a slot or a global
   `(module, name)`. Today `Desugar`'s `Core` and `Scopes`' frames hold identifiers as byte lists.
   The questions are when they get a `Name` type, what a layer is, and how the layer reaches `desugar`
   from the expander. A signature's type names aren't resolved at all: `Lower` reads each as a global of
   `Main`.
2. **Claims.** A macro body can print, define globals and throw, so expansion is *evaluation*. SPEC's
   claims for `lower` ("returns exactly `specs.lower tree`", "Total") stay true of expanded trees. The
   program-level claim that would carry expansion already exists in the code
   (`run_program ≡ specs.run_program`), and SPEC.md states it since `9b82921`.
3. **Worlds.** A staged top level is one where a statement sees what the statements before it defined. Julia says
   exactly what "sees" means with world age: methods, constants, types and the kinds of globals each have a
   range of worlds, and running code reads them in its own. Verne has the ranges for methods and not for the
   rest. The questions are what a program can observe of them, and at which milestone.

Three smaller problems follow from loading Base:
- **`@generated`.** M12's "out of scope" isn't compatible with loading Base: indexing with three or more
  non-scalar indices, `BitArray` indexing, `permutedims!` and `unique(dims)` reach fully generated methods.
- **Two lowerers.** Upstream Base boots under flisp lowering, while Verne follows JuliaLowering, the
  default lowerer in 1.14. The differences are listed below, and Base depends on none that was found.
- **Load cost.** Verne's global and method lookup is linear, so defining grows quadratically. At slice A's
  size, defining takes about half of the time and parsing most of the rest.

## Evidence

**Verne today** (rechecked at `1bde1a2`).
- `docs/SPEC.md:159,162`: "`lower(tree)` returns exactly `specs.lower tree`" and "Total".
- `lower/src/run.rt:293-294`: `run_program` already `ensures { result ≡ rn.run_program fuel top }`, an
  exact claim over a fuel-bounded spec. `lower/specs/Run.antt:119-134` folds desugar, resolve, lower and
  `eval_ir` over the statements, "resolved with the globals that exist when it is reached" (`:2`), each run in
  the process the earlier ones left. #864 made its step a `State` step and left the claim as it was.
- `lower/specs/` is 2,636 lines of AnTT (`Desugar` 617, `Scopes` 468, `Lower` 754, `Reval` 572, `Run`
  191, `Lib` 32, `Lemmas` 2). Lines with `List ℕ`: 58 in `Desugar`, 43 in `Scopes`, 19 in `Lower`,
  13 in `Reval`. **43 of `Desugar`'s and 22 of `Scopes`' name an identifier before resolution**
  ([names.md](../reviews/07/names.md), line by line). Names are compared in seven spec helpers (`has`,
  `in_frame`, `lookup`, `top_global`, `first_assign`, `mem`, `first_dup`), and with literals in two more
  (`curly_ok`, `Desugar.antt:270-271`; `converts`, `Lower.antt:663-666`).
- **`Lower` reads names that nothing resolved.** A signature's and a field's types (`PType`) go through `Res` as
  written (`Scopes.antt:133,140`), and `type_op` makes each a global of `Main` (`Lower.antt:589-594`;
  `linearize.rt:1211-1222`). So do a supertype (`sup_operand`, `:635-637`) and the name a definition defines
  (`Scopes.antt:127-140,448-456`). *Corrects the review*, which said that no line of `Lower` needs a layer.
- `ir/specs/Lib.antt:21-24,31`: the IR's global is already `global : Module → List ℕ → Operand`, with
  `Module = main | base | core`.
- `ast/specs/Lib.antt:38`: the identifier node is `sym : List ℕ → Span → Expr`. 193 lines in 11 files match or
  build it: `Desugar.antt` 33, `proofs/Front.antt` 87, `lower/src/lib.rt` 36, and 37 elsewhere. A `Span` is built at
  10 sites, and no pattern takes one apart (`reviews/07/README.md` §1).
- `lower/BUILD.bazel:15`: `lower` already depends on `//crates/verne/eval`. The specs do too: `Reval.antt`
  imports eval's `Process`, `EvalIr`, `Eval` and `Builtins` (lines 32-40), and `Lower.antt:46`
  uses `Eval`.
- `eval/src/process.rt:74-79`: a `Global` is a name and a binding kind (`Assigned`, `Constant`, `Declared`,
  `Imported`, `:57-64`), with no module and no world range. `:86-94`: `Defs` holds the world counter. `:115-127`:
  `Process` is `{globals, trace, defs, bodies, heap}`, first-order (vectors and an option, no closures or
  addresses). `:151-161`: `find` scans the globals linearly.
- **Worlds in Verne:** a frame has a world, a call keeps its caller's, and dispatch reads method entries in it
  (`eval/specs/EvalIr.antt:56-64,179-238`; `dispatch/src/lib.rt:47-81`). Only a new function and a method advance
  the counter (`eval/src/define.rt:62-86`). A type, a constant and a new global don't, and global reads ignore the
  world.
- **An old type prints as if it were the new one.** After `struct P` is redefined with another field, `println(p)`
  for an old `p` gives `P(1)`, and `typeof((p, P(3, 4)))` gives `Tuple{P, P}`
  (`reviews/07/probes/show_old.jl`, on the binary built from `main` at 21:18 on 2026-12-23). Julia gives
  `@world(P, a:b)(1)` and `Tuple{@world(P, a:b), P}`.
- **An old type's constructor builds the new type.** With `Q = P`, then a `struct P` whose field is a `Float64`,
  `Q(1)` is an old `P` in Julia (`probes/old_worlds.jl`, 4). In Verne it is a new one that holds the `Int` 1 in its
  `Float64` field: `r_new` names its type as the global `P`, read when the constructor runs (`Lower.antt:723`).
- **A global assignment emits no `latestworld`** (`Lower.antt:706,719`; `lower/README.md:126-128`). Definitions do
  (`:626,648,684`).
- #31 lists "`@generated` is out of scope and says so", and the builtin macros the prelude needs.
  *Rechecked with `gh issue view`.*

**Julia's macros and hygiene** (source at the tag, probes on 1.14.0-rc1):
- `base/syntax.jl:3-6`: `mutable struct ScopeLayer` with `mod::Module` and
  `escaped::Union{Nothing, ScopeLayer}`; `:19-25` a `SyntaxContext` holds the layer; JuliaLowering uses
  these (`JuliaLowering.jl:16`). *Rechecked.* A layer is a mutable object compared by identity: each
  expansion makes a new one (`macro_expansion.jl:271-273`), and layers are dictionary keys
  (`known_layers` at `macro_expansion.jl:4`, `layer_ids` at `scope_analysis.jl:59`). Probe
  `reviews/07/probes/layers.jl`: two expansions of one macro, `@settmp 1; @settmp 2`, give two distinct
  locals named `tmp` (`slotnames` `[#self#, tmp, tmp]`), and a second macro of the same module,
  `@gettmp`, reads the global, not `@settmp`'s local. *Found in review.*
- `bindings.jl:173-180`: names resolve by `NameKey(name, layer)`. A global's module is the identifier's
  own `mod` if it has one, else the layer's (`base/syntax.jl:339-344`). The identifier's own `mod` is set
  for #32026 compatibility (`compat.jl:293-315`). *Found in review.*
- `macro_expansion.jl:287-311`: the layer scheme is "similar to racket's flip-scope operation, but simpler
  and less powerful". `escape` moves to the parent layer; `hygienic-scope` makes a layer with a given
  module; `adopt_scope` and `rebase_layers` replace layers wholesale (`syntax.jl:355-384`,
  `eval.jl:37-73`). All of this is done with parent-linked chains. *Found in review.*
- **The macro world** (research phase; `reviews/07/README.md` §4, `probes/macro_worlds.jl`):
  - `_eval` reads the world counter once for each statement, just before it lowers it (`eval.jl:851-855`).
    `MacroExpansionContext` carries that one `world` (`macro_expansion.jl:5,9`), and `expand_macro` finds and runs
    each macro in it (`:241,247,264`).
  - The whole statement is expanded before any of it runs. So in `begin h() = 1; @use end`, where `@use`'s body
    calls `h`, there is no `h` (`UndefVarError`), under either lowerer. `h() = 1; @use` on one line is two
    statements, and works.
  - If an earlier macro's *body* defines `h` as it expands, a later macro of the statement doesn't see it
    (`MethodError`), nor a new global, a redefined `const` or a redefined macro. It does see a new value of a
    global that existed, and a changed heap object.
  - `@eval` in a macro's body evaluates in the macro's own module, at the latest world, and leaves the body's
    world as it was: `@eval h() = 1; h()` in one body is a `MethodError`, and `invokelatest(h)` works. The code the
    macro returns runs after all expansion, in the latest world, and sees `h`.
  - **An expansion can be several statements.** One whose head is `toplevel` runs part by part, each expanded and
    lowered when it is reached (`probes/old_worlds.jl`, 6). Base's `@deprecate` returns one (`deprecated.jl:218,228`).
    Verne's `flat` flattens the file once, before anything runs (`Run.antt:144-150`).
  - Exceptions: a computed macro name is evaluated with `jl_toplevel_eval`, with a TODO that its world is wrong
    (`:183-207`), and `Meta.lower` and the other callers of C's `jl_lower` pass world `~0`, which means the latest
    (`runtime.jl:375-382`).
- **Two macro kinds by edition** (`macro_expansion.jl:232-278`). Old `Expr` macros get `(LineNumberNode,
  module, Expr…)`, and their result is converted back and given the new layer. New `Syntax` macros get the
  syntax with its context. The files of Base define only old ones, but JuliaLowering adds new methods to **14 of
  Base's macros** (`@inline`, `@noinline`, `@eval`, `@nospecialize`, `@generated`, `@isdefined`, `@label`, `@goto`,
  `@locals`, `@__FUNCTION__`, `@ccall`, `@cfunction`, `GC.@preserve`, `Experimental.@opaque`;
  `syntax_macros.jl:18-344`), and `expand_macro` tries those first whatever the caller's edition (`:240-252`).
  *Corrects the review's "Base's are old".*
- **What of hygiene shows** (`probes/hygiene.jl`): a macro's local keeps its plain name in `slotnames` and in an
  `UndefVarError`. `macroexpand` prints a renamed one, `var"#1#tmp"`, whose number is a count.
- Macro counts in `boot.jl` plus the `Base_compiler.jl` closure: 1,881 calls of 38 macros, led by docstrings 653,
  `@nospecialize` 312, `@inline` 282, `@inbounds` 158, `@boundscheck` 66, `@noinline` 51 and `@eval` 49. By kind: 653
  docstrings; 832 metadata (`@nospecialize`, `@inline`, the `@_*_meta` effect macros, `@constprop`); 252 bounds checks;
  42 GC preserves; 102 code generators (`probes/base_counts.jl`). *Corrects* the review's 1,525: its script parsed
  Base with 1.13's syntax, and lost the rest of every file that uses newer syntax (`reviews/07/README.md` §5).
- Julia's interpreter treats `Expr(:boundscheck)` as `true` and ignores `:inbounds`, `:meta` and
  `:loopinfo` (`src/interpreter.c:373-376`). So an interpreter's `@inbounds` is a no-op, as #31 says.

**`@generated`** (source at the tag, probes on 1.14.0-rc1):
- `f(x) = if @generated; :("gen") else "fallback" end; println(f(1))` prints `gen` by default and under
  `--compile=yes`, and `fallback` under `--compile=min` and `--compile=no`. *Rechecked.* So an
  interpreter that always takes the `else` branch behaves as Julia's own interpreter mode does. The manual
  says "it is essential for the two implementations to behave identically" (`metaprogramming.md:1511`).
  A bounded read of Base's 12 optionally generated methods found no observable difference between
  branches; `evalpoly(::Complex, ::Tuple)`, whose generated branch uses a different-looking algorithm,
  gives the same bits on 10,000 random inputs (`reviews/07/probes/evalpoly.jl`).
- Fully generated methods: `base/multidimensional.jl:1032` (`_unsafe_getindex!`), `:1071`
  (`_unsafe_setindex!`), `:1383-1771` (`BitArray` paths, `permutedims!`, `_unique_dims`). *Rechecked.*
  **Corrected:** one and two non-scalar indices reach hand-written `@eval` methods (`:1037,1041`;
  `:1075,1079`), "to save compile time"; only three or more reach the generator
  (`reviews/07/probes/trace_getindex3.jl`). Those `@eval` methods need `@eval`, interpolation and
  `Base.Cartesian`'s macros at load time, so loading `multidimensional.jl` needs macros even without
  `@generated`.
- `src/method.c:854`: while a generator runs, the task's world is set to the method's `primary_world`.
  *Rechecked.* JuliaLowering's `lower_generated_code` runs the generator, then lowers its result like a
  macro expansion (`JuliaLowering/src/runtime.jl:244-260`).
- The 1.14 sysimage has 20 methods with a generator among 11,292 in Base and Core. The `Base_compiler.jl`
  prefix has only the optional kind: 7 sites in `abstractarray.jl`, `namedtuple.jl` and `ntuple.jl`.
  *Both rechecked.*

**Two lowerers** (`reviews/07/README.md` §5 and §9). `base/Base_compiler.jl:416-418` includes `flfrontend.jl` and sets
flisp as the parser and lowerer. JuliaLowering is included and activated only near the end of `base/Base.jl` (lines
333-334). In a running 1.14, `Core._lower` is JuliaLowering's `core_lowering_hook`, so it is the default lowerer for
user code. Upstream Base is written and tested against flisp's lowering. *Rechecked.*
- **What JuliaLowering reproduces:** `compat.jl` keeps flisp's quirks for old-edition code, which is Base's and every
  program's: function names in macro expansions (#32026), readable all-underscore names (#60626, #18621), `#self#`,
  `if @generated`, and an unescaped `global x` that declares in the caller's module.
- **What still differs in behaviour** (`probes/lowerers.jl`): the macro world; the order of calls in `a() < b() < c()`
  (left to right, where flisp calls the middle first); `(x, y) = (1, g())` where `g` assigns `x`; what an unescaped
  assignment in a macro makes at top level; and eight or so forms that only one accepts, #939's among them.
- **Base depends on none that was found.** By expanding: 0 of 17,376 statements depend on the macro world
  (`probes/base_macro_world.jl`). By lowering every statement with both lowerers and evaluating none
  (`probes/lower_base.jl`): of 20,733, none fails under one alone, and warnings, boxes, methods and defined globals
  agree. Nine bodies call in another order, with no effect that shows. In the finished image, so bootstrap is unchecked.

**Load cost** (measured in this review, `reviews/07/README.md` §2; CPU seconds, median of three, a
loaded machine, so ±20%):
- `Base.jl`'s include closure is 199 files, 138,176 lines and 14,076 top-level statements (`probes/base_counts.jl`):
  9,345 definitions, 2,168 documented ones, 718 `const`, 288 types, 107 top-level `for`, 68 bare calls. *Corrects*
  `cnt.jl`'s 119,984 lines and 8,363 statements. Slice A is 4,501 statements, 35,095 lines and 6,016 methods. The
  largest tables in the sysimage are `Core.kwcall` 1,206, `iterate` 288 and `show` 258 (`cnt3.jl`).
- The base report's runs, repeated: 4,000 / 8,000 / 16,000 one-method functions 0.40 / 1.24 / 3.89 s
  (reported 0.38 / 1.08 / 3.7); 1,000 / 4,000 / 8,000 methods of one function with 100 calls
  0.45 / 5.05 / 10.82 s (reported 0.45 / 3.4 / 11.9). *Rechecked.*
- Slice-A-shaped programs (`reviews/07/slice_a.py`: the same lines and methods as slice A, tables of
  1,206, 288 and 258 methods and a Zipf tail): 6,786 statements, 6,591 methods, 37,951 lines take
  **1.44–1.64 s: parse 0.59, lower about 0.15, define about 0.8**. Half the size takes 0.53–0.62 s;
  double, 4.74 s (define 3.3). Parse is linear (about 16 µs a line), lowering linear and small, and the
  define time grows fourfold each time the program doubles. *Measured.*
- Julia's image code (`src/staticdata.c`, 4,795 lines, plus `staticdata_utils.c`, 1,108) is mostly about
  raw pointers, native code and incremental images, which Verne doesn't have. *Rechecked (line counts).*

**World age and binding partitions** (research phase; `reviews/07/README.md` §6 and §7):
- A binding has one value cell and a chain of partitions, `[min_world, max_world] ↦ (kind, restriction)`
  (`src/julia.h:934-953,970-977`). The restriction is a constant's value or a global's declared type. **A plain
  global's value has no world range**, only its kind does (`src/module.c:1027-1042`).
- What advances the counter, and by how much, is a small table (`probes/expected/world_bumps.out`): 1 for a new
  `const` or a global's first assignment, 2 for a new function, 4 for a new `struct` with a typed field, 0 for a later
  assignment.
- **A program with no `eval`, macros or tasks can read a closed partition in three ways** (found by trying each
  construct, so a search and not a proof):
  1. *Printing an old type, or a value of one.* `check_world_bounded` (`base/show.jl:1173-1191`) walks the chain
     of the type's own name to the newest constant that is a type *under this one*, and prints `@world(P, a:b)` if that
     partition is closed. It doesn't ask what world the task is in. A type whose name now holds a subtype of it prints
     plainly.
  2. *A top-level `try` that an exception leaves.* The exception puts back the world the `try` was entered in
     (`src/rtutils.c:273,309`, `src/interpreter.c:722-723`), so the `catch` reads the old constants, methods and
     types, and a new global is undefined. Since 1.12; 1.11 reads the new ones (`probes/try_world.jl`). It lasts until
     the next `latestworld`, which lowering puts before a global assignment, a definition and a closure: `f()` in a
     `catch` can give 1, and 2 after a `global v = 5` (`probes/old_worlds.jl`, 1).
  3. *An exception kept and shown later.* `MethodError` and `UndefVarError` carry a world, and their text
     compares it with the present.
- **#773 and its fix.** The patches session's fix (branch `verne/redefined-type-names`, local) keeps
  `@world(Point, a:b)` and adds a hint after any message that contains one: "`@world(Point, …)` is an older
  definition of `Point`, which has since been redefined". So both the form and the hint need Verne to know that a
  type is old. RFC 08 classes the numbers as Relation, equal up to renaming, and quick fix 10 has the harness do
  that.
- **What `infer` may know of a global** (`probes/infer_globals.jl`): `[x + k for x in Int[]]` is `Any[]` for `k = 1`,
  `Int64[]` for `const k = 1` and for `global k::Int = 1`, and follows a redefined `const` in functions defined
  before. In a statement that calls `Core.declare_const` with no `latestworld`, it goes by the old constant. The
  compile mode doesn't matter. In a `catch`, it answers for the old methods (`probes/old_worlds.jl`, 3).

**Three bugs of 1.14's lowering** (`reviews/07/README.md` §10), all three `upstream-julia` issues of Verne's:
- **#939:** `quote; global a; a = 1; end` in a macro is an error. The declaration moves to the caller's layer, and the
  assignment stays in the macro's (`desugaring.jl:103-131`, `scope_analysis.jl:602-608`). It is wider than the issue
  says: at top level and in a `let` too. It is a question of scope, not of worlds. Four of Julia's own tests expect the
  other answer, and are marked broken (`test/core.jl:2876-2879` and three more).
- **#936** (closures made in a loop) and **#937** (a labelled `break`) come from the analysis that decides whether a
  captured variable is boxed. It runs after scope resolution, on ids, so nothing that expansion hands to lowering
  reaches it. Boxing also shows in element types: #936's shape gives `Any[]` on 1.13.5 and `Int64[]` on rc1.

**The literature** (from the base report, abstracts or [memory], unchecked unless marked):
- Flatt's *Binding as Sets of Scopes* (POPL 2016) is more general than Julia's parent-linked layer chain;
  JuliaLowering's own comment says the same (above, *checked*).
- Flatt's *Composable and Compilable Macros* (ICFP 2002) explains phase separation, which Julia
  deliberately doesn't have: a macro sees the module's run-time state as of the statement's world.
- Procedural macros that run arbitrary code have no hygiene theorem as strong as those for pattern
  macros. Stansifer and Wand's *Romeo* (ICFP 2014) gives binding safety for procedural macros with
  declared binding forms [memory].
- Lean 4 names carry macro scopes, which printing erases (Ullrich and de Moura, *Beyond Notations*, IJCAR
  2020) [memory]: prior art for the renaming alternative.

## Proposal

1. **`Name` as an abbreviation now, before M7's closures; a record at M12.**
   - *Where:* identifiers that scope resolution resolves, in `Desugar`'s `Core` and `Scopes`' frames:
     variables, and the type and function names a signature or definition reads (in a macro, `x::T`
     resolves `T` hygienically too). Not keyword names, operator text or field names, which are never
     resolved. Not `Reval` or the IR: after resolution a name is a slot, a display name, or a
     global that becomes `(module, name)` with M11, as the IR's globals already are.
   - *When:* #740 is closed, so nothing holds it up. Before M7's closures, so that captured-variable
     analysis is written against `Name`. An abbreviation unfolds, so it enforces nothing. It makes the later
     sweep a search instead of a classification.
   - *First, or with it: `resolve` resolves a signature's types,* a supertype, and the name a definition defines.
     Today `Lower` does, always to `Main`. M9's static parameters need `T` looked up as a local, and hygiene needs its
     layer. Doing it in `Scopes` lets the claim "no name reaches `Lower` unresolved" be true, and keeps the record out
     of `Lower.antt` and `linearize.rt`.
   - *The record, at M12:* `Name = {bytes, layer : ℕ}`, with a layer table in the expander's state,
     `id ↦ {module, parent : Option id}`, and a fresh id per expansion. A layer is an identity, as
     Julia's is; a value `{module, escaped}` would merge the locals of two expansions. An identifier may
     also carry a module of its own (JuliaLowering's `mod`, for #32026). Model Julia's parent-linked
     chain, which is what JuliaLowering implements, not scope sets.
   - *How the layer reaches `desugar`:* in the node's annotation, beside the span, as JuliaLowering's
     `SyntaxContext` is. By reading, that is 10 sites that build a `Span` and about 21 patterns in `Desugar` (with
     their arms in `lib.rt`) that must bind the span they ignore today, and no proof pattern. A new argument of
     `sym` would change 193 lines in 11 files.
2. **Expansion is interpreter work: one more step of the existing fold.**
   - `expand : Fuel → Process → Tree → Outcome (Tree × Process)`. Each macro is found and run in the world
     that `Defs.world` holds when the statement starts, as JuliaLowering does. **Decided** by the evidence above,
     for user code and for Base's files. The process is threaded through, so values and the counter flow from
     one macro to the next, while definitions made on the way wait for the statement's code.
   - So expansion needs no new rule for worlds. `expand` runs a macro's body by `eval_ir`'s own machine, whose
     frame takes that world instead of the latest, and `eval` inside a body runs at the latest and puts the
     frame's world back.
   - A computed macro name and `Meta.lower` use the latest world in 1.14, one by an admitted mistake. Refuse
     the first until a program needs it.
   - `run_one` becomes expand, then desugar, resolve, lower and run, as now. **One statement can expand to several:** if
     the result's head is `toplevel`, `run_one` runs its parts in turn, each expanded in the world it starts in.
     So `flat` applies to an expansion too, and not only to the file.
   - The program claim stays `run_program ≡ specs.run_program`, exact and fuel-bounded, as SPEC.md now states it.
   - `lower` keeps its claims over expanded trees, and `lower-refines` (over resolved trees) is
     untouched. `lower` takes no "expand" parameter: it never calls expansion, while expansion calls
     lowering and `eval_ir` to run macro bodies, as JuliaLowering's `eval_macro_name` does. What `lower`
     may assume of its input are shape laws: no macro call left, and every identifier's layer chain ends
     at the statement's base layer (JuliaLowering's `assert_expandable`). Laws about the process don't
     hold, since a macro body may `eval`.
   - Termination of expansion moves to fuel, as evaluation's does. "Total" stays true of `lower`.
3. **`Expr` macros first, after M8.** That is what Base uses. They need `Expr`, `Symbol` and `Vector{Any}`
   as heap values (M8, M9) and, for most macro bodies, strings (M10). For M11's prelude, the annotations
   #31 lists, expanded as no-ops, are a stopgap the prelude doesn't grow beyond. Upstream loading uses
   Base's own definitions of them, not special cases in Rattle. Verne needs no `Syntax` macros of its own: no file
   of Base defines one. But an ordinary program's `@eval`, `@inline` and 12 others run the methods that
   JuliaLowering adds, so where those differ from Base's old ones, the new ones are the reference.
4. **Reword M12's `@generated` line.**
   - **Optionally generated** (`if @generated … else … end`): take the `else` branch, as Julia's
     interpreter mode does.
   - **Fully generated:** a macro-like evaluation at the method's `primary_world`, with argument types as
     values, lowering the returned `Expr` as the body. Observable effects in a generator are refused, not
     given a defined count. Needed for three-index array indexing, `BitArray` indexing, `permutedims!`
     and `unique(dims)`.
5. **Follow JuliaLowering for Base's files too.** One lowerer, for user code and Base, since Base depends on no
   difference that was found. The order of calls does change in nine bodies: eight have comparisons such as
   `first(region) <= first(span) <= last(region)`, and one a splat in an `@eval`. None of those calls has an effect.
   The differences are the list to try first if a Base function misbehaves under Verne.
   - **#939: accept the form, and give 1**, under ADR 0001, with a case file at M12. With names compared by bytes and
     layer, the macro's `global a` and its `a = 1` meet in one frame, as they do now when written by hand
     (`Scopes.antt:56,198-207,237-240`). The error is what would need a special case. Julia's own tests have the
     answer for a macro used in its own module.
   - *From another module's macro* the right answer is open to argument: `global b = 1` sets the caller's `b`, and
     flisp's `global b; b = 1` sets the macro module's. ADR 0001 then says to copy Julia, which is the error.
   - **#936, #937:** M7's closures share a variable that Julia 1.13 shared. The staged top level doesn't touch them.
6. **Make defining linear before building a system image.**
   - Index globals and give each function its own method table under unchanged contracts (RFC 10's
     stage 1). At slice A's size this should take the load from about 1.5 s to under a second (forecast).
   - Keep Verne's state first-order (no host closures or addresses in values), so a snapshot stays cheap
     to add later.
   - Snapshot `Process` when loading all of Base is in reach: its parse alone is about 2.2 s today. The
     claims would be `decode (encode p) = some p`; `decode` is total and yields only well-formed states;
     and running `Q` from the image of `P` equals running `P; Q`, given that `P` ended normally and read
     nothing from the environment. The image keeps `P`'s trace (or the claim is stated as
     `trace (P; Q) = trace P ++ trace (Q from the image)`), the world counter (`Defs.world`), and which
     source file each method's site is a byte offset into. Anything that reads the environment (paths,
     time, RNG seed) runs after load, as Julia's `__init__` does.
7. **Give globals their worlds in three steps, each before the first program that can tell.**

   | When | What a program can observe | What Verne needs |
   |---|---|---|
   | **Now** (M6 is on `main`) | an old type, printed by `println` or in an error: `@world(P, a:b)`; an old type's constructor | Whether a type is old: its own name now holds a type *under it* that is another one. `Process.globals` already says so, with no world numbers. Until Verne prints the form, refuse, as SPEC.md asks. And a constructor's `new` must make the type it was defined for, not what the name holds now |
   | **With that form** (quick fix 10, #773) | `a:b`, compared up to renaming, and #773's hint | For each type, the world its binding began in and the one it ended in, kept with its declaration: one number for each *global* can't give both after two redefinitions. Types, constants and new globals must advance `Defs.world`, by Julia's amounts: with fewer, `a:b` can print as `a:a`, which renaming doesn't hide |
   | **M10, `try`** | a `catch` that reads what its `try` changed; an exception shown later | A handler that saves the frame's world and puts it back. **`latestworld` emitted wherever JuliaLowering does**, before a global assignment and a closure too. `since : ℕ` on each global, the world its kind or constant last changed in: a read in a world before `since` needs a closed partition, and is refused. `MethodError` and `UndefVarError` carry their world |
   | **M11, modules and `const`** | a redefined `const`, typed globals, `using` | The whole table in one step: `(module, name) ↦` a value cell and a list of `[min, max] ↦ (kind, value or declared type)` |
   | **M12, `eval` and macros** | old worlds everywhere: macro bodies, `invokelatest`, `invoke_in_world` | Nothing more |

   - *Why `since` and not partitions at M10:* it is one number beside the kind, with the right `latestworld`s it never
     gives a wrong answer (it answers or refuses), and M11 changes the table's key anyway. Methods need no table of
     their own: their entries have ranges, and dispatch reads them. Without the `latestworld` before a global
     assignment, though, a call after one in a `catch` would run the old method where Julia runs the new.
   - *What doesn't move `since`:* a later assignment, and the first one to a name that a bare `global x` declared. Both
     are globals already, and a global's value has no world.
   - *A backdated constant* read from an older world is refused, as `docs/design/world-age.md` already plans.
     A `catch` can reach one without `eval`.
8. **Keep the kind of a global visible to `infer`.** `infer` (RFC 06, `rfc/06`) is given `Defs`, the callee and the
   argument types, and no globals. When it reads bodies (RFC 06's stage 1), it also needs, for each global a body
   names, what the partition of the caller's world holds: a constant's value, a declared type, or neither, which is
   `Any`. So:
   - the process keeps `assigned` and `constant` apart, as it does now, and no layer may turn a global that is
     assigned once into a constant;
   - M11 adds the declared type, which `infer` reads and assignment converts to;
   - `infer`'s world is the caller's, as dispatch's is, and not the latest. The two first differ in M10's `catch`, where
     `[h(x) for x in Int[]]` still has the old `h`'s type. RFC 06 says that `World` can be the latest until M12 (its
     open questions): it is until **M10**.

## Alternatives

- **Rename to fresh byte names instead of layers.** Simple, but printing an `Expr`, `@__MODULE__` and
  error messages expose the renaming unless printing erases it, as Lean 4 does with macro scopes. Then
  it is a `Name` with extra parts under another encoding.
- **A layer as a value `{module, escaped}`.** Merges the hygienic locals of two expansions of one macro
  (probe above). Rejected.
- **The layer as a new argument of `sym`.** Simplest to state; changes every pattern over `sym`.
- **The record now, not an abbreviation.** Enforces the discipline from M7's closures on, at the cost of
  one session. #740 has landed, so nothing collides with it. Follow-up item 3 measures what it costs.
- **flisp's lowering for Base's files, JuliaLowering's for the rest.** Exact by construction, at the price of two
  lowerings with two sets of proofs, for differences that Base doesn't show.
- **flisp's macro world** (each macro in the latest). Simpler to state, since expansion then has no world of its
  own. It differs from 1.14 on user code, and Base doesn't need it.
- **Whole partitions at M10.** Exact in a `catch` where `since` refuses. It builds the table twice, since M11 adds the
  module to its key.
- **Refuse any definition inside a `try`.** Simpler than `since`, and refuses programs that Verne could run: those
  whose `try` ends normally.
- **Special-case Base's macros in Rattle.** Works for a prelude (#31's list); doesn't scale to loading
  upstream.
- **Phase separation (Racket).** Julia deliberately doesn't separate phases, so it would change
  behaviour.
- **Copy `staticdata.c`'s image design** (about 5,900 lines). It solves raw-pointer, native-code and
  incremental-image problems that Verne doesn't have.
- **Compile the prelude into the binary as `CodeInfo` literals.** Saves parsing and lowering, which is
  about 40% of a slice-A load today and most of it once defining is linear. Worth measuring against a
  snapshot when all of Base loads.

## Experiment

Two spikes. Both were run in this review, the first by reading and the second by measurement
([../reviews/07/README.md](../reviews/07/README.md)).

1. **The `Name` record.** The draft's plan: introduce `abbrev Name` in `lower/specs`, make it a record
   with a unit second field, and count the proofs that break.
   - *Result, by reading* (when the review started, the machine was over the brief's build threshold;
     later a build would have been cold, and a record also needs the Rattle code changed first): about 70
     spec lines in `Desugar` and `Scopes`, nine definitions and lemmas in `Front.antt:142-279`, and two
     code files (`lib.rt`, `scopes.rt`). No proof in `Refine`, `Reval` or the other proof files
     depends on how a pre-resolution name is represented. By the draft's own criterion, few proofs break,
     because names go through seven helpers, so the record's urgency is refuted.
   - *Left out by the draft's plan:* how the layer reaches `desugar` (above), which costs more than the
     record itself if it goes through `sym`.
   - *Recounted at `1bde1a2`:* 65 spec lines (43 and 22); for the record, about 23 more that project the bytes,
     about 103 code lines in three files (`linearize.rt` too), and the same nine definitions and lemmas, of which seven
     change in text.
   - *Still to run, one session with a warm cache:* the abbreviation over those lines
     (`bazel build //crates/verne/lower`, nothing should break), then the record and the code's `Name`
     struct, counting open goals.
2. **Load-shaped benchmarks.** Generated files shaped like slice A, timed in three variants (parse only,
   lowered but never defined, full).
   - *Result:* about 1.5 s, with the define time growing fourfold each time the program doubles and
     taking half the time or more. Parse is about 0.6 s and linear. This supports "measure, fix lookup,
     no image yet" for slice A. For all of Base, the parser alone (about 2.2 s) would bring the image or a
     faster parser forward.
   - *Not covered:* macro expansion, strings, modules, parametric methods, Base's own top-level
     computation.

## Decide by

- **`Name` as an abbreviation: now, before M7's closures.** Cost: one session of renaming, 65 lines. Cost later: the
  classification done by hand here, plus whatever closures, static parameters and `catch` variables add.
- **A signature's types resolved in `Scopes`: with M7's closures, and before M9's static parameters.**
- **The record, the layer table and the layer's route into `desugar`: at M12's start.** The late cost is
  small (measured by reading).
- **SPEC.md's program claim: done** (`9b82921`, `7245646`).
- **An old type's printing, and its constructor: now.** Both are wrong output on programs that Verne accepts.
- **`since` on globals, the handler's world, and `latestworld` before a global assignment: in the design of M10's first
  layer.** Partitions: in M11's.
- **Which world macros run in: decided,** the statement's. It binds at M12.
- **Whether M11's prelude uses macros: in M11's design.** Proposed: no, beyond #31's no-op annotations.
- **`@generated` wording: whenever #31 is next edited.** Low cost either way.
- **Load cost: measured for slice A.** Repeat under T4 (#243) with `slice_a.py` once strings and modules
  run. Decide on an image when loading all of Base is in reach.

## Open questions

- Should the M11 prelude be written in Base's style, so that it can be replaced file by file?
- Settled: **M11's module design takes `(module, name) ↦ partitions` in one step** (proposal 7), with `since` before
  it, at M10.
- Settled: **Verne needs no `Syntax` macros of its own.** The methods JuliaLowering adds to 14 of Base's macros are
  the reference for what those macros do.
- Settled: **for Base's files, Verne follows JuliaLowering's macro world,** the statement's. The kept
  alternative is flisp's (Alternatives).
- Should Verne copy 1.14's `catch`, which can't see what its `try` defined? It looks like a bug since 1.12
  (`reviews/07/README.md` §8), and the manual doesn't mention it. Copying it is the default (ADR 0001).
- Should Verne fix #939 for a macro of another module too? Proposed: no, until Julia does (proposal 5).
- What startup time is acceptable? Must a run without an image give identical output? (It should.)

## Related proposals

- **RFC 10, Performance runway:** a staged plan to make Verne faster without weakening contracts. Its
  **stage 1** (indexed globals, per-function method tables) fixes the linear lookups this RFC wants fixed
  before any image. Its stage 0 is builtin-name lookup and build flags, which the load benchmark doesn't
  reach.
- **RFC 06, Inference as semantics:** asked that `const` and non-`const` globals stay apart to `infer`.
  Proposal 8 says how, and that `infer` also needs the declared type and the caller's world, from M10 on and not
  M12. Whether a captured variable is boxed shows in element types, so RFC 06's `infer` needs M7's answer to it.
- **RFC 08, Fidelity charter:** world numbers are Relation. The relation covers more than `MethodError`s, since
  every `show` of an old type prints them, and it holds only if Verne's counter moves when Julia's does.
- **RFC 02, The machine:** a handler saves the frame's world, and an exception restores it.
- **RFC 11, Proofs about programs:** a program logic over `reval`. It doesn't depend on this RFC's
  staging: `run_program ≡ specs.run_program` already says what a macro-free program means. It reads
  contract macros from the AST before lowering, which keeps working only if Verne reads them before
  expansion (or expansion leaves them in place).
- **RFC 04, Reference semantics and coverage:** names `eval_ir` as the reference and wants refinement to
  cover every form. Its coverage plan is unchanged, since `lower-refines` is over resolved trees. It
  suggests translation validation for macro expansion. It isn't needed there: the expander's code can be
  proved equal to its spec function by function, as `desugar`'s is, and macro bodies run through
  `eval_ir`, whose code is already equal to its spec (`eval/src/eval_ir.rt:901-902,911-912`).
- **The index** (`docs/frontier/README.md`, not edited here): line 82's "`Name` now; staging before M11"
  and line 106's "Now (while #740 and M7 land) … RFC 07's `Name` abbreviation" should become "`Name`
  after #740, before M7's closures; SPEC's program claim now; staging at M12".

## Would become

- An amendment to SPEC.md's lowering section: done (`9b82921`, `7245646`).
- An issue: a value of a redefined type prints as the new type's (wider than #773), and an old type's constructor builds
  the new type.
- A line in M10's epic (#29): a `catch` at top level restores the world its `try` was entered in, and a global
  assignment is preceded by `latestworld`.
- An ADR 0001 case for each of #936 and #937 (M7) and #939 (M12).
- Corrections to `docs/design/world-age.md` (six, listed in `reviews/07/README.md` §7).
- Amendments to M12 (#31): macros after M8; `@generated` reworded; the prelude's macros marked as a
  stopgap.
- An issue for the `Name` abbreviation, with a signature's types resolved in `Scopes`, before M7's closures (#26).
- A load-cost benchmark under T4 (#243), from `reviews/07/slice_a.py`.

## Follow-up work

RFC 07 is complete when the `Name` build spike has run in all three steps (abbreviation, record, the layer's
route into `desugar`) and the load timings are retaken on a quiet machine. Items 0, 1 and 6 were done on
2026-12-23, in the research phase. Items 2 to 5 need builds.

0. [x] **#740 is closed** (2026-12-23), and every layer of it is on `main`, so items 2–4 wait for nothing.
1. [x] **State the program claim in SPEC.md.** Done in `9b82921`, made exact in `7245646`: the lowering section states
   that `run_program` returns exactly `specs.run_program fuel top` (`lower/src/run.rt:293-294`), that macros won't
   change `lower`'s claims, and what the two semantic theorems cover and assume (quick fix 01's correction to the
   sentence beside it). Quick fix 01's other two edits, `lower/README.md:179` and `lower/specs/Reval.antt:9-10`, are
   still its own.
2. [ ] **Build the `Name` abbreviation.** Add `abbrev pub Name` to `lower/specs/Desugar.antt` and use it
   at every identifier that scope resolution resolves, in `Desugar` and `Scopes`: variables, and the
   type and function names a signature or definition reads. Not keyword names, operator text or field
   names, and nothing after resolution. The classification at `1bde1a2` is [names.md](../reviews/07/names.md), line
   by line.
   - Starts from: nothing on the branch.
   - Forecast, counted at `1bde1a2`: **65 spec lines** (43 in `Desugar`, 22 in `Scopes`), and the names that
     `Lower.antt:589-594,635-637,663-666` reads (types and supertypes). No constructor has been added since `4b500b9`.
     An abbreviation unfolds, so nothing should break: one build.
   - **Done when:** `bazel build //crates/verne/lower` proves it with no proof edited, and the RFC states
     the lines changed. It adds no claim, so no bug is planted.
3. [ ] **Build the record `Name` and count what breaks.** Make it
   `record Name { bytes : List ℕ; layer : ℕ }`, with a parsed name at layer 0, and turn the code's
   `Vec<u8>` names into a `Name` struct in `lower/src/lib.rt` and `lower/src/scopes.rt`. Count the open
   goals, then close them.
   - Starts from: item 2.
   - Forecast, counted at `1bde1a2`: the 65 lines above, about 23 more spec lines that project the bytes (18 in
     `Scopes`, 5 in `Lower`), and about 103 code lines in **three** files (`lib.rt` 53, `scopes.rt` 45, `linearize.rt`
     5). In proofs, the nine definitions and lemmas at `lower/proofs/Front.antt:147-272`, seven of which change in
     text; `sym-corr` (`:1283`) and `lower_stmt-m4` (`:1787`) unchanged; no proof in `Refine`, `Reval` or the other
     proof files. If `resolve` first resolves signature types, supertypes and the names that definitions define,
     `Lower.antt` and `linearize.rt` drop out. Three to five build cycles **[inferred]**.
   - **Done when:** `bazel build //crates/verne/lower` proves it; a planted bug that compares only the
     bytes in one of the four `same` calls on two names (`scopes.rt:188,226,359`, `lib.rt:1612`) is refused;
     and the RFC states the open goals before they were closed, the lemmas edited and the build cycles. It
     stays in `spike:` commits unless the decision on when the record comes changes.
4. [ ] **Carry the layer beside the span.** Put the layer in the node's annotation, beside the span
   (`ast/specs/Lib.antt:31`, `ast/src/lib.rt:44`), as JuliaLowering's `SyntaxContext` does, and have
   `desugar` read it into `Name`. The RFC argues this route by reading only: "only the places that build
   a `Span` literal change". The recount found about 21 patterns more, against 193 lines for the other route. Building
   it is what settles the route **[inferred]**.
   - Starts from: item 3.
   - Forecast, counted at `1bde1a2`: 10 sites that build a `Span` (`ast/specs/Lib.antt:264,268`;
     `ast/src/lib.rt:633,643`; `lower/specs/Desugar.antt:219,383`; `lower/src/lib.rt:707,709,711,1140`) and the model
     at `ast/src/lib.rt:51`; about 21 patterns in `Desugar.antt` that must bind the span, and their arms in `lib.rt`.
     About 55 lines, against 193 for the `sym` route; two or three build cycles **[inferred]**.
   - **Done when:** `bazel build` proves `ast`, `lower`, `eval` and `cli` with the layer in the
     annotation, and the RFC states the sites changed against the `sym` route's 193 lines.
5. [ ] **Retime the load-shaped benchmarks on a quiet machine.** Rerun `reviews/07/run.py` (the base
   report's two runs) and the four programs of `reviews/07/slice_a.py` in their three variants (parse,
   lower-only, full), in five interleaved rounds with the 1-minute load under 14. The review's medians
   were taken at load 11–77 (±20%). Say which of quick fix 14, quick fix 07 (`o3`) and #740's layers the
   binary has. Also time the parse of `Base.jl`'s whole include closure, which the RFC extrapolates to
   about 2.2 s from 16 µs a line (route **[inferred]**: the CLI's parse variant per file, or
   `syntax/driver`).
   - Starts from: `reviews/07/slice_a.py`, `reviews/07/run.py`.
   - Forecast: one build of `//crates/verne/cli/verne` and about an hour of timing **[inferred]**. RFC
     10's follow-up already timed stage 1's indexes on its spikes `c961b68` and `12af84d` (`a3k`: 0.26 s
     at O3, 0.61 s at dev level): cite those, or time `rfc/10`'s proved indexes if they exist by then.
   - **Done when:** the RFC's load-cost evidence and `reviews/07/README.md` §2 give quiet-machine medians
     with their load averages; "define grows fourfold per doubling" and "about 2.2 s in the parser for all
     of Base" are marked measured or corrected; and "under a second with linear defining" cites a
     measured number.
6. [x] **Search Base for the macro-world difference.** Done in the research phase:
   - the differences between the lowerers are under **Two lowerers** above and in `reviews/07/README.md` §9;
   - `reviews/07/probes/base_macro_world.jl` expands Base's macro calls and watches the world counter: **0 of 17,376
     top-level statements depend on flisp's macro world**;
   - `reviews/07/probes/lower_base.jl` lowers all of Base with both lowerers, and finds no statement that needs flisp;
   - `reviews/07/probes/new_macros.jl`: 14 of Base's macros have a method for the 1.14 edition, all added by
     JuliaLowering, and Base's own files define none.

**Depends on:** items 2–4 on nothing (#740 is closed). Item 5 on nothing, but its numbers change once quick fix 14
is on `main` (half of `a_dbl`'s define-time growth is that rescan, by RFC 10's follow-up), and it uses RFC 10's
follow-up if that has run first.

**Touches:** `lower/specs/Desugar.antt`, `lower/specs/Scopes.antt`, `lower/specs/Lower.antt`, `lower/src/lib.rt`,
`lower/src/scopes.rt`, `lower/src/linearize.rt`, `lower/proofs/Front.antt`, and perhaps
`lower/proofs/Invariants.antt` (the loop invariants of `in_frame`, `lookup`, `top_global`, `has` and
`mem`, read as unchanged); for item 4, `ast/specs/Lib.antt`, `ast/src/lib.rt`, and wherever `eval`, `cli`
and the `ast`, `eval` and `lower` drivers build a span; `docs/frontier/reviews/07/` (scripts, probes,
results). Not `eval`'s specs, `Refine`, `Reval`, `dispatch` or `types`.

## Claims checked

**In the research phase**, against `1bde1a2` and 1.14.0-rc1. The review's table follows.

| Claim | Verdict | Evidence |
|---|---|---|
| #740 is closed, and its layers are on `main` | confirmed | `gh issue view 740`; `Desugar`, `Scopes`, `lib.rt` and `scopes.rt` are the same at `4b500b9` and `1bde1a2` |
| About 70 spec lines name an identifier before resolution | corrected: 65 | `reviews/07/names.md`, 43 and 22 |
| No line of `Lower` needs a layer; two code files change | wrong | `PType` names reach `type_op` unresolved (`Lower.antt:589-594`, `linearize.rt:1211-1222`) |
| Nine definitions and lemmas of `Front.antt` change | partly | The same nine, at `:147-272`; seven in text |
| Beside the span, "only the places that build a `Span` literal change" | partly | 10 such sites, and about 21 `e_sym x _` patterns that must bind the span |
| Macros of one statement run in one world | confirmed | `macro_worlds.jl`; `eval.jl:851-855`, `macro_expansion.jl:264`; not through `Meta.lower` |
| Base's macros are old | partly | Its files define only old ones; JuliaLowering adds new methods to 14 (`new_macros.jl`) |
| Base may depend on flisp's macro world | no | `base_macro_world.jl`: 0 of 17,376 statements |
| Base may depend on another of flisp's differences | none found | `lower_base.jl` |
| `Base.jl`'s closure is 119,984 lines and 8,363 statements | wrong | 138,176 and 14,076: `cnt.jl` parsed as 1.13 and missed 32 files (`base_counts.jl`) |
| Slice A has 1,525 macro calls and 2,995 statements | wrong | 1,881 and 4,501, for the same reason |
| Verne doesn't model binding partitions | confirmed | `eval/src/process.rt:57-79` |
| `[min, max] ↦ kind and value` (`world-age.md`) | partly | Right for constants; a global's value has no range (`module.c:1027-1042`) |
| Old worlds need `eval` to be seen | wrong | A top-level `catch` sees one (`try_world.jl`), and so does `println` of an old value (`show_old.jl`) |
| Only a `MethodError` shows raw world ages (#773) | wrong | Every `show` of an old type does |
| #939 is rejected in a function | wider | At top level, in a `let` and from another module's macro too (`macro_global.jl`) |
| Inference sees a `const` global and not a plain one (RFC 06) | confirmed, extended | `infer_globals.jl`: a declared type too, and in the caller's world |

**In the review**, against `7f00e9a` (still `main`) and Julia 1.14.0-rc1 (sources from a clean export
of the tag). Probes are in `../reviews/07/probes/`. The counts of Base's macro calls and statements in this
table are too low, whatever its verdict says: the table above has the right ones.

| Claim (draft) | Verdict | Evidence |
|---|---|---|
| SPEC says "`lower(tree)` returns exactly `specs.lower tree`" and "Total" | confirmed | `docs/SPEC.md:159,162` |
| `lower/specs` is 2,401 lines (Desugar 579, Scopes 467, Lower 703, Reval 448, Run 170, Lib 32, Lemmas 2) | confirmed | `wc -l` at `7f00e9a` |
| `List ℕ` lines: 56 Desugar, 43 Scopes, 19 Lower, 13 Reval | confirmed | `grep -c` at `7f00e9a` |
| Specs name variables as `List ℕ` "throughout `Desugar`, `Scopes`, `Lower` and `Reval`" | partly | Variables appear by name only in `Desugar` and `Scopes`; `Lower` and `Reval` see slot ids, globals, display and builtin names; two of `Scopes`' 43 are lists of ids (`block`, `Opening.ids`) |
| Examples `Scopes.antt:33,43-44,75`, `Reval.antt:76` | partly | Lines are right; `Reval.antt:76` (`invoke_r`) takes a builtin's name, not a variable |
| `Run.antt:1-10`: the program run is staged per statement | confirmed | `lower/specs/Run.antt:1-10,117-139` |
| `lower/BUILD.bazel:15`: `lower` depends on `eval`, so no build cycle | confirmed | Line 15 is `//crates/verne/eval`; `Reval.antt:24-33` imports eval's specs too |
| `process.rt:74-79`: a `Global` has no module and no world range | confirmed | `eval/src/process.rt:74-79`; `Defs` (`:89-94`) does hold a world counter |
| `process.rt:89-111`: `Process` is `{globals, trace, defs, bodies}` | confirmed | `:104-111` |
| `process.rt:136-145`: `find` scans linearly | confirmed | `:136-145` |
| `world-age.md:44-46` models binding partitions | confirmed | `docs/design/world-age.md:44-47` |
| #31 lists "`@generated` is out of scope" | confirmed | `gh issue view 31`; it also lists builtin macros for the prelude |
| M6 and M7 "landing now (#740)" | wrong | #740 is M6 (`abstract type`, `struct`, `typeof`/`isa`/`<:`); M7's closures and keyword methods are open in #26 |
| `syntax.jl:3-27`: `ScopeLayer {mod, escaped}` inside a `SyntaxContext` | confirmed | `base/syntax.jl:3-6,19-25` |
| Hygiene needs `(name, layer)`, as JuliaLowering's `ScopeLayer {mod, escaped}` | partly | `NameKey(name, layer)` at `bindings.jl:173-180`; but a layer is a mutable object compared by identity, and an identifier may carry its own `mod` (`syntax.jl:339-344`, `compat.jl:293-315`); `probes/layers.jl` gives `[#self#, tmp, tmp]` |
| Later `layer = {module, escaped : Option layer}` | wrong | As a value it merges two expansions' locals (`probes/layers.jl`); needs an identity (fresh id) |
| Model Julia's parent-linked chain, not scope sets | confirmed | JuliaLowering implements chains; `macro_expansion.jl:287-311` compares them to Racket's flip-scope, "simpler and less powerful" |
| `macro_expansion.jl:5,9`: one `world` per lowering | confirmed | Lines 5 and 9; `probes/macro_world.jl`: `MethodError` within one statement, `42` in the next |
| `macro_expansion.jl:264`: `_invoke_in_world(ctx.world, …)`; base report's line 115 wrong | confirmed | Line 264 at the tag |
| A macro body can print, define globals and throw | confirmed | `probes/macro_world.jl` on 1.14.0-rc1 |
| 1,525 macro calls, 41 distinct, `@doc` 506, `@nospecialize` 303, `@inline` 210, `@inbounds` 110, `@boundscheck` 47, `@eval` 29 | confirmed | `cnt2.jl` against a clean export of the tag, same numbers; 41 counts four macros twice (37 macros); 506 are docstrings (`Core.@doc`) |
| "Macros aren't an M12 extra: Base needs them before almost anything else" | partly | True for loading upstream Base; 1,454 of 1,525 calls are docstrings or interpreter no-ops (`interpreter.c:373-376`); only 71 calls of 10 macros generate code; macros need M8's heap values |
| `if @generated` prints `gen` by default, `fallback` under `--compile=min` and `--compile=no` | confirmed | `g.jl` in all four modes (`yes` also `gen`) |
| The manual requires the two branches to behave identically | confirmed | `doc/src/manual/metaprogramming.md:1511` |
| Fully generated at `multidimensional.jl:1032,1071` | confirmed | Definitions at those lines |
| Non-scalar multidimensional indexing reaches them | partly | One or two indices reach `@eval` methods at `:1037,1041` (`:1075,1079`); three or more reach `:1032` (`probes/trace_getindex3.jl`) |
| `method.c:854`: the generator runs at `primary_world` | confirmed | `src/method.c:854` |
| 20 methods with a generator among 11,292 | confirmed | `cnt2.jl` on 1.14.0-rc1 |
| The `Base_compiler.jl` prefix has only the optional kind | confirmed | The 7 `if @generated` sites in the closure are in `abstractarray.jl`, `namedtuple.jl`, `ntuple.jl`; every full one is in files `Base.jl` loads |
| `Base_compiler.jl:416` includes `flfrontend.jl`; JuliaLowering at `Base.jl:333-334` | confirmed | Lines 416-418 and 333-334; in a running 1.14 `Core._lower` is JuliaLowering's hook |
| The differences between the two lowerers were not enumerated | partly | One found: macro world (`probes/flisp.jl` with `macro_world.jl`; `runtime.jl:252`); `compat.jl` lists others JuliaLowering reproduces |
| `Base.jl`'s closure: about 8,400 statements, 5,700 definitions, 1,200 `@doc`, 422 `const`, 205 types, 56 `for`, 60 calls | confirmed | `cnt.jl` against the tag: 8,363; 5,703; 1,208; 422; 205; 56; 60 |
| 1,000 / 4,000 / 8,000 methods of one function took 0.45 / 3.4 / 11.9 s | confirmed | 0.45 / 5.05 / 10.82 s CPU (three runs, one for 8,000; loaded machine) |
| 4,000 / 8,000 / 16,000 one-method functions took 0.38 / 1.08 / 3.7 s | confirmed | 0.40 / 1.24 / 3.89 s |
| Definition is quadratic, over one table shared by all functions | confirmed | Growth: ×3.1 per doubling (one-method functions), define ×4 per doubling (slice-A shapes) |
| "Loading is mostly defining" | partly | At slice A's size, defining is about half to 60% of CPU, parse 35–40%; at Base's full size parse alone is about 2 s |
| Slice A's tables: `Core.kwcall` 1,206, `iterate` 288, `show` 258 | partly | Right numbers (`cnt3.jl`), but for the whole sysimage, not slice A |
| `staticdata.c` 4,795 lines, `staticdata_utils.c` 1,108 | confirmed | `wc -l` at the tag |
| Scope sets are more general than Julia's chain | confirmed | `macro_expansion.jl:287-311` says so |
| Flatt 2002 on phase separation; no strong hygiene theorem for procedural macros | not checked | [memory]; *Romeo* (ICFP 2014) may qualify the second [memory] |
| `lower : (KnownBindings, ExpandedTree) → IR` "stays pure, total and proved, as now" | confirmed | `linearize.rt:1356-1357` (`lower ≡ lw.lower`); known globals enter through `resolve` (`Run.antt:53-56`) |
| The program claim "becomes" `run_program` refines `specs.run` | wrong | It exists, stronger (equality): `lower/src/run.rt:293-294`; expansion adds a step to `run_one` |
| An abstract "expand" parameter keeps `lower`'s proofs free of the evaluator state | wrong | `lower` never calls expansion; `reval` and its proofs already import eval's `Process` (`Reval.antt:24-33`) |
| Verne's state is first-order | confirmed | `process.rt:74-111`: vectors, an option, a counter |
| RFC 10's stage 0 fixes the linear lookups | wrong | Stage 1 does (`rfcs/10-performance-runway.md:127`); stage 0 is builtin-name lookup and build flags |
| RFC 11 needs the staged claim to say what a program means | partly | RFC 11 doesn't say so; the existing `run_program` claim covers macro-free programs |
| RFC 04 suggests translation validation for macro expansion | confirmed | `rfcs/04-reference-semantics-and-coverage.md:98-99` |
