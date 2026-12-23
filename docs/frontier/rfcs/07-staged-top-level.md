# RFC 07: A staged top level: expansion is evaluation, and names carry scope layers

> **Verdict: revise.** 2026-12-23, Opus review of `7f00e9a`.
> - **The `Name` urgency rested on a late change sized wrongly.** A layer is read only to resolve scopes.
>   `Lower`, `Reval` and `Refine` see slot ids and globals, and the IR's globals already carry a module.
>   By reading, a record `Name` changes about 70 lines of `Desugar` and `Scopes`, nine lemmas in
>   `Front.antt` and two code files, whether done now or later. An `abbrev` costs a renaming session and
>   enforces nothing. The cost the draft missed is how the layer reaches `desugar`: through `ast`'s `sym`,
>   which `Desugar` and `Front` match 120 times.
> - **The proposed layer `{module, escaped}` is wrong.** Julia's layers are identities: two expansions of one
>   macro give two distinct locals of one name (probed), so a layer needs a fresh id. An identifier can
>   also carry a module of its own (JuliaLowering's #32026 compatibility).
> - **The program claim already exists,** exact and fuel-bounded (`lower/src/run.rt:293-294`).
>   Expansion becomes one more step of `run_one`, before `desugar`. `lower-refines` is untouched, and
>   `lower` needs no abstract "expand" parameter: expansion calls lowering and evaluation, not the
>   reverse.
> - **`A[1:2, :]` on a `Matrix` doesn't reach a generator** at the tag: hand-written `@eval` methods
>   cover one and two indices. Three or more indices do, as do `BitArray` paths, `permutedims!` and
>   `unique(dims)`.
> - **Load cost, measured:** a slice-A-shaped load takes about 1.5 s of CPU: parse 0.6 s, lower 0.15 s,
>   define 0.8–1.0 s, and the define time grows fourfold each time the program doubles. Linear defining
>   (RFC 10's stage 1, not stage 0) should bring it under a second (forecast: parse and lowering alone are
>   0.75 s). All of Base would spend about 2 s in the parser alone.
> - **Macros can't come before M8** (`Expr`, `Symbol` and `Vector{Any}` are heap values), and 95% of
>   slice A's 1,525 macro calls are docstrings or annotations that Julia's own interpreter reduces to
>   plain code. "Before almost anything else" holds for loading upstream Base, not for M11's prelude.
>
> This edit makes those changes. Left to the maintainer: when `Name` comes (proposed: after #740's last
> layer, before M7's closures), how the layer reaches `desugar`, and whether to run the build spike
> (scoped in [../reviews/07/README.md](../reviews/07/README.md)). Brief:
> [../reviews/07-staged-top-level.md](../reviews/07-staged-top-level.md).

*Scratch draft, 2026-12-23. Not a decision. Paths without a prefix are under `crates/verne/`; line numbers
at `7f00e9a`, which `main` still is. Julia line numbers are at tag `v1.14.0-rc1`. Research behind it: the
[base](../research/base.md) report §2.2–2.5, R2, R4, R5, P2, P3, and the
[proofeng](../research/proofeng.md) report P2 item 4. The review's probes, generator and measurements are
in [../reviews/07/](../reviews/07/README.md).*

## Context

Verne is Julia 1.14's core, written in Rattle (a verified language that looks like Rust), with specs and
proofs in AnTT. A horizon goal is to load upstream Julia `Base` rather than keep a prelude of its own
(#101).

Milestones involved (`docs/SPEC.md:244-256`):
- **M6 Types:** landing now, in layers (#740: `abstract type`, `struct`, `typeof`/`isa`/`<:` as
  callables). Its layers edit `Desugar`, `Scopes` and `Lower`.
- **M7 Functions and dispatch:** methods, defaults and varargs have landed (#656, #739). Closures and
  captured variables, keyword methods and `do` blocks are still open (#26). Closures will add lambda
  scopes and captured-variable analysis to `Scopes`: the most name-heavy code still to come.
- **M8 Heap and arrays:** the collector, `Vector`, `Symbol`. A macro takes and returns `Expr` values, so
  macros need M8.
- **M11 Modules and the CLI:** `module`, `import`, `using`, `const`, `global`, the prelude in Julia, a
  REPL. Modules change globals after resolution (`(module, name)`), not the layer.
- **M12 Metaprogramming:** `quote`, `Expr`, `eval`, `macro`, hygiene. Its epic (#31) says "`@generated`
  is out of scope and says so", and lists builtin macros for the prelude (`@assert`, `@show`, `@inbounds`
  as a no-op, `@inline`, `@time`).

Code touched: the lowering specs in `lower/specs/` (`Desugar`, `Scopes`, `Run`), the program driver
`run::run_program`, `ast`'s identifier node, SPEC.md's lowering section, and the process state in
`eval/src/process.rt`.

## Problem

Loading upstream Base needs macros early: the files Julia loads before its compiler (`boot.jl` plus the
`Base_compiler.jl` include closure) contain 1,525 macro calls. Most of them are not code generators: 509
are docstrings, and 945 are annotations that Julia's own interpreter reduces to a no-op or to the code they wrap
(`@nospecialize`, `@inline`, the effect macros, `@inbounds`/`@boundscheck`, GC preserves). The other 71
calls, of 10 macros, generate code (`@eval` 30, `@assert` 10, `@isdefined` 9, `@generated` 6, …). M11's
prelude can avoid all of them; upstream Base can't.

Two design questions follow, and they are cheaper to settle before the code they touch grows:

1. **Names.** Hygiene resolves an identifier by `(name, layer)`, as JuliaLowering's `NameKey` does. The
   layer is needed only until scope resolution. After it, a name is a slot or a global
   `(module, name)`. Today `Desugar`'s `Core` and `Scopes`' frames hold identifiers as byte lists.
   The questions are when they get a `Name` type, what a layer is, and how the layer reaches `desugar`
   from the expander.
2. **Claims.** A macro body can print, define globals and throw, so expansion is *evaluation*. SPEC's
   claims for `lower` ("returns exactly `specs.lower tree`", "Total") stay true of expanded trees. The
   program-level claim that would carry expansion already exists in the code
   (`run_program ≡ specs.run_program`), but SPEC.md doesn't state it.

Three smaller problems follow from loading Base:
- **`@generated`.** M12's "out of scope" isn't compatible with loading Base: indexing with three or more
  non-scalar indices, `BitArray` indexing, `permutedims!` and `unique(dims)` reach fully generated methods.
- **Two lowerers.** Upstream Base boots under flisp lowering, while Verne follows JuliaLowering, the
  default lowerer in 1.14. One difference is found so far (macro world, below).
- **Load cost.** Verne's global and method lookup is linear, so defining grows quadratically. At slice A's
  size, defining takes about half of the time and parsing most of the rest.

## Evidence

**Verne today.**
- `docs/SPEC.md:159,162`: "`lower(tree)` returns exactly `specs.lower tree`" and "Total". *Rechecked.*
- `lower/src/run.rt:293-294`: `run_program` already `ensures { result ≡ rn.run_program fuel top }`, an
  exact claim over a fuel-bounded spec. `lower/specs/Run.antt:117-139` folds desugar, resolve, lower and
  `eval_ir` over the statements, "resolved with the globals that exist when it is reached", each run in
  the process the earlier ones left. SPEC.md doesn't state this claim. *Found in review.*
- `lower/specs/` is 2,401 lines of AnTT (`Desugar` 579, `Scopes` 467, `Lower` 703, `Reval` 448, `Run`
  170, `Lib` 32, `Lemmas` 2). Lines mentioning `List ℕ`: 56 in `Desugar`, 43 in `Scopes`, 19 in `Lower`,
  13 in `Reval`. *Rechecked.* By kind (review): about 46 of `Desugar`'s and 25 of `Scopes`' are
  identifiers before resolution: variables, and the type and function names that a signature or
  definition reads. None of `Lower`'s or `Reval`'s are, because they see slot ids, globals, display names
  and builtin names. Names are compared in seven spec helpers (`has`, `in_frame`, `lookup`, `top_global`,
  `first_assign`, `mem`, `first_dup`) and in five `same` calls in the code (`scopes.rt:187,225,358`,
  `lib.rt:862,1499`).
- `ir/specs/Lib.antt:21-24,31`: the IR's global is already `global : Module → List ℕ → Operand`, with
  `Module = main | base | core`. *Found in review.*
- `ast/specs/Lib.antt:38`: the identifier node is `sym : List ℕ → Span → Expr`. `Desugar.antt` matches it
  32 times and `proofs/Front.antt` 88 times. *Found in review.*
- `lower/BUILD.bazel:15`: `lower` already depends on `//crates/verne/eval`. The specs do too: `Reval.antt`
  imports eval's `Process`, `EvalIr`, `Eval`, `Builtins` and `Reflect` (lines 24-33), and `Lower.antt:44`
  imports `Eval`. So "keep `lower`'s proofs free of the evaluator's state" is already not the case for
  `reval`. *Rechecked, extended.*
- `eval/src/process.rt:74-79`: a `Global` is a name and a binding kind, with no module and no world
  range. `:89-94`: `Defs` holds the world counter (`world: u64`). `:104-111`: `Process` is
  `{globals, trace, defs, bodies}`, first-order (vectors and an option, no closures or addresses).
  `:136-145`: `find` scans the globals linearly. *Rechecked.*
- `docs/design/world-age.md:44-47` models binding partitions (`[min, max] ↦ kind`); the code's globals have
  none. *Rechecked.*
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
- `macro_expansion.jl:5,9`: `MacroExpansionContext` carries one `world`, fixed for the lowering.
  `:264`: each macro runs with `_invoke_in_world(ctx.world, …)`. *Rechecked.* Exception: a computed macro
  name is lowered and evaluated with `jl_toplevel_eval`, with a TODO that its world is wrong (`:183-207`).
- Probe `reviews/07/probes/macro_world.jl`: a macro body prints, defines a global and throws, all at
  expansion. A method that one macro's body defines (`Core.eval`) is not visible to a later macro in the
  same top-level statement (`MethodError`); it is in the next statement. *Rechecked.*
- `macro_expansion.jl:232-278`: two macro kinds by edition. Old `Expr` macros get `(LineNumberNode,
  module, Expr…)`, and their result is converted back and given the new layer. New `Syntax` macros get the
  syntax with its context. Base's are old. *Found in review.*
- Macro counts in `boot.jl` plus the `Base_compiler.jl` closure: 1,525 calls, 41 distinct names (37
  macros: `@doc`, `@nospecialize`, `@nospecializeinfer` and `@eval` each appear under two spellings), led
  by docstrings 506, `@nospecialize` 303, `@inline` 210, `@inbounds` 110, `@boundscheck` 47, `@eval` 29.
  *Rechecked by rerunning `research/probes/base/cnt2.jl` against a clean export of the tag.* By kind:
  509 docstrings; 718 metadata (`@nospecialize`, `@inline`, `@noinline`, `@propagate_inbounds`, the
  `@_*_meta` effect macros, `@constprop`); 185 bounds checks; 42 GC preserves; 71 code generators.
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

**Two lowerers.** `base/Base_compiler.jl:416-418` includes `flfrontend.jl` and sets flisp as the parser
and lowerer. JuliaLowering is included and activated only near the end of `base/Base.jl` (lines
333-334). In a running 1.14, `Core._lower` is JuliaLowering's `core_lowering_hook`, so it is the default
lowerer for user code. Upstream Base is written and tested against flisp's lowering. *Rechecked.*
- One difference, probed on 1.14.0-rc1 with flisp switched back on (`reviews/07/probes/flisp.jl`): under
  flisp a macro sees a method that an earlier macro of the same top-level statement defined; under
  JuliaLowering it doesn't. `runtime.jl:252` says so too ("flisp … uses the latest world for macros").
- JuliaLowering reproduces flisp's quirks for old-edition code in `compat.jl`: function names in macro
  expansions (#32026), readable all-underscore static parameters (#60626), `#self#`, and
  `if @generated`. Base is old-edition code. Whether Base depends on the world difference was not
  searched.

**Load cost** (measured in this review, `reviews/07/README.md` §2; CPU seconds, median of three, a
loaded machine, so ±20%):
- `Base.jl`'s include closure has 8,363 top-level statements and 119,984 lines: 5,703 function
  definitions, 1,208 docstrings, 422 `const`, 205 types, 56 top-level `for`, 60 bare calls. Slice A is
  2,995 statements, 35,095 lines and 6,016 methods. The largest tables in the sysimage are `Core.kwcall`
  1,206, `iterate` 288 and `show` 258. *Rechecked (`cnt.jl`, `cnt3.jl` against the tag).*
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

1. **`Name` as an abbreviation, after #740 and before M7's closures; a record at M12.**
   - *Where:* identifiers that scope resolution resolves, in `Desugar`'s `Core` and `Scopes`' frames:
     variables, and the type and function names a signature or definition reads (in a macro, `x::T`
     resolves `T` hygienically too). Not keyword names, operator text or field names, which are never
     resolved. Not `Res`, `Lower` or `Reval`: after resolution a name is a slot, a display name, or a
     global that becomes `(module, name)` with M11, as the IR's globals already are.
   - *When:* after #740's last layer lands, since #740 edits the same lines, and before M7's closures,
     so that captured-variable analysis is written against `Name`. An abbreviation unfolds, so it
     enforces nothing. It makes the later sweep a search instead of a classification.
   - *The record, at M12:* `Name = {bytes, layer : ℕ}`, with a layer table in the expander's state,
     `id ↦ {module, parent : Option id}`, and a fresh id per expansion. A layer is an identity, as
     Julia's is; a value `{module, escaped}` would merge the locals of two expansions. An identifier may
     also carry a module of its own (JuliaLowering's `mod`, for #32026). Model Julia's parent-linked
     chain, which is what JuliaLowering implements, not scope sets.
   - *How the layer reaches `desugar`:* in the node's annotation, beside the span, as JuliaLowering's
     `SyntaxContext` is. A new argument of `sym` would change every pattern over it (120 in `Desugar` and
     `Front`).
2. **Expansion is interpreter work: one more step of the existing fold.**
   - `expand : Fuel → Process → Tree → Outcome (Tree × Process)`, pinned to the world at the statement's
     start (`Defs.world`), as JuliaLowering pins it.
   - `run_one` becomes expand, then desugar, resolve, lower and run, as now. The program claim stays
     `run_program ≡ specs.run_program`, exact and fuel-bounded. SPEC.md should state that claim now,
     since it already holds without expansion.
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
   Base's own definitions of them, not special cases in Rattle.
4. **Reword M12's `@generated` line.**
   - **Optionally generated** (`if @generated … else … end`): take the `else` branch, as Julia's
     interpreter mode does.
   - **Fully generated:** a macro-like evaluation at the method's `primary_world`, with argument types as
     values, lowering the returned `Expr` as the body. Observable effects in a generator are refused, not
     given a defined count. Needed for three-index array indexing, `BitArray` indexing, `permutedims!`
     and `unique(dims)`.
5. **Watch the lowering mismatch.** Before loading Base, list the differences between flisp lowering and
   JuliaLowering on old-edition code, starting from JuliaLowering's `compat.jl` and the macro-world
   difference. Then decide which one Verne follows for Base's files.
6. **Make defining linear before building a system image.**
   - Index globals and give each function its own method table under unchanged contracts (RFC 10's
     stage 1). At slice A's size this should take the load from about 1.5 s to under a second (forecast).
   - Keep Verne's state first-order (no host closures or addresses in values), so a snapshot stays cheap
     to add later.
   - Snapshot `Process` when loading all of Base is in reach: its parse alone is about 2 s today. The
     claims would be `decode (encode p) = some p`; `decode` is total and yields only well-formed states;
     and running `Q` from the image of `P` equals running `P; Q`, given that `P` ended normally and read
     nothing from the environment. The image keeps `P`'s trace (or the claim is stated as
     `trace (P; Q) = trace P ++ trace (Q from the image)`), the world counter (`Defs.world`), and which
     source file each method's site is a byte offset into. Anything that reads the environment (paths,
     time, RNG seed) runs after load, as Julia's `__init__` does.

## Alternatives

- **Rename to fresh byte names instead of layers.** Simple, but printing an `Expr`, `@__MODULE__` and
  error messages expose the renaming unless printing erases it, as Lean 4 does with macro scopes. Then
  it is a `Name` with extra parts under another encoding.
- **A layer as a value `{module, escaped}`.** Merges the hygienic locals of two expansions of one macro
  (probe above). Rejected.
- **The layer as a new argument of `sym`.** Simplest to state; changes every pattern over `sym`.
- **The record now, not an abbreviation.** Enforces the discipline from M7's closures on, at the cost of
  one session that collides with #740 if done before it lands. Reasonable if done right after #740.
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
   - *Still to run, one session with a warm cache, after #740 lands:* the abbreviation over those lines
     (`bazel build //crates/verne/lower`, nothing should break), then the record and the code's `Name`
     struct, counting open goals.
2. **Load-shaped benchmarks.** Generated files shaped like slice A, timed in three variants (parse only,
   lowered but never defined, full).
   - *Result:* about 1.5 s, with the define time growing fourfold each time the program doubles and
     taking half the time or more. Parse is about 0.6 s and linear. This supports "measure, fix lookup,
     no image yet" for slice A. For all of Base, the parser alone (about 2 s) would bring the image or a
     faster parser forward.
   - *Not covered:* macro expansion, strings, modules, parametric methods, Base's own top-level
     computation.

## Decide by

- **`Name` as an abbreviation: after #740's last layer, before M7's closures.** Not "now": #740 edits the
  same lines. Cost: one session of renaming. Cost later: the classification this review did by hand,
  plus whatever closures, static parameters and `catch` variables add.
- **The record, the layer table and the layer's route into `desugar`: at M12's start.** The late cost is
  small (measured by reading).
- **SPEC.md's program claim: now, as a documentation fix.** It states what `run.rt:293-294` already
  proves.
- **Whether M11's prelude uses macros: in M11's design.** Proposed: no, beyond #31's no-op annotations.
- **`@generated` wording: whenever #31 is next edited.** Low cost either way.
- **Load cost: measured for slice A.** Repeat under T4 (#243) with `slice_a.py` once strings and modules
  run. Decide on an image when loading all of Base is in reach.

## Open questions

- Should the M11 prelude be written in Base's style, so that it can be replaced file by file?
- Does M11's module design take `(module, name) → binding partitions` in one step?
  `docs/design/world-age.md` models partitions; the code's globals have none.
- Does Verne ever need 1.14's new `Syntax` macros (edition 1.14 and later), or only `Expr` macros, which
  is what Base uses?
- For Base's files, does Verne follow flisp's macro world (latest) or JuliaLowering's (the statement's)?
- What startup time is acceptable? Must a run without an image give identical output? (It should.)

## Related proposals

- **RFC 10, Performance runway:** a staged plan to make Verne faster without weakening contracts. Its
  **stage 1** (indexed globals, per-function method tables) fixes the linear lookups this RFC wants fixed
  before any image. Its stage 0 is builtin-name lookup and build flags, which the load benchmark doesn't
  reach.
- **RFC 11, Proofs about programs:** a program logic over `reval`. It doesn't depend on this RFC's
  staging: `run_program ≡ specs.run_program` already says what a macro-free program means. It reads
  contract macros from the AST before lowering, which keeps working only if Verne reads them before
  expansion (or expansion leaves them in place).
- **RFC 04, Reference semantics and coverage:** names `eval_ir` as the reference and wants refinement to
  cover every form. Its coverage plan is unchanged, since `lower-refines` is over resolved trees. It
  suggests translation validation for macro expansion. It isn't needed there: the expander's code can be
  proved equal to its spec function by function, as `desugar`'s is, and macro bodies run through
  `eval_ir`, whose code is already equal to its spec (`eval/src/eval_ir.rt:941-942`).
- **The index** (`docs/frontier/README.md`, not edited here): line 82's "`Name` now; staging before M11"
  and line 106's "Now (while #740 and M7 land) … RFC 07's `Name` abbreviation" should become "`Name`
  after #740, before M7's closures; SPEC's program claim now; staging at M12".

## Would become

- An amendment to SPEC.md's lowering section: state the program claim (`run_program ≡
  specs.run_program`), and say that `lower`'s claims are about expanded trees.
- Amendments to M12 (#31): macros after M8; `@generated` reworded; the prelude's macros marked as a
  stopgap.
- An issue for the `Name` abbreviation, after #740 and before M7's closures (#26).
- A load-cost benchmark under T4 (#243), from `reviews/07/slice_a.py`.

## Follow-up work

RFC 07 is complete when SPEC.md states the program claim, the `Name` build spike has run in all three
steps (abbreviation, record, the layer's route into `desugar`), the load timings are retaken on a quiet
machine, and Base has been searched for the one known difference between the two lowerers.

1. [ ] **State the program claim in SPEC.md.** Add to SPEC.md's lowering section that `run_program`
   returns exactly `specs.run_program fuel top`, an exact claim over a fuel-bounded spec
   (`lower/src/run.rt:292-294` at `4b500b9`), and that `lower`'s claims are about expanded trees. The
   same paragraph holds the sentence quick fix 01 replaces (`docs/SPEC.md:155-157`), so word the two
   together.
   - Starts from: nothing on the branch.
   - Forecast: a few lines of SPEC.md, no build. The RFC calls it "a documentation fix".
   - **Done when:** `docs/SPEC.md`'s lowering section states the claim with its `file:line`, and agrees
     with quick fix 01's corrected text.
2. [ ] **Build the `Name` abbreviation.** Add `abbrev pub Name` to `lower/specs/Desugar.antt` and use it
   at every identifier that scope resolution resolves, in `Desugar` and `Scopes`: variables, and the
   type and function names a signature or definition reads. Not keyword names, operator text or field
   names, and nothing after resolution (`Res`, `Lower`, `Reval`). The classification at `7f00e9a` is in
   `reviews/07/README.md` §1; redo it at the starting commit, since #740 has added names
   (`Desugar.antt` has 58 lines with `List ℕ` at `4b500b9`, against 56).
   - Starts from: nothing on the branch.
   - Forecast: about 70 spec lines; the RFC gives "one session with a warm cache" for this and item 3
     together. An abbreviation unfolds, so nothing should break: one build.
   - **Done when:** `bazel build //crates/verne/lower` proves it with no proof edited, and the RFC states
     the lines changed. It adds no claim, so no bug is planted.
3. [ ] **Build the record `Name` and count what breaks.** Make it
   `record Name { bytes : List ℕ; layer : ℕ }`, with a parsed name at layer 0, and turn the code's
   `Vec<u8>` names into a `Name` struct in `lower/src/lib.rt` and `lower/src/scopes.rt`. Count the open
   goals, then close them.
   - Starts from: item 2.
   - Forecast: by reading, about 70 spec lines in two files, nine definitions and lemmas in
     `lower/proofs/Front.antt:142-279` (at `7f00e9a`) and two code files; `sym-corr` and
     `lower_stmt-m4` unchanged; no proof in `Refine`, `Reval` or the other proof files. Three to five
     build cycles **[inferred]**.
   - **Done when:** `bazel build //crates/verne/lower` proves it; a planted bug that compares only the
     bytes in one of the five `same` calls is refused; and the RFC states the open goals before they
     were closed, the lemmas edited and the build cycles. It stays in `spike:` commits unless the
     decision on when the record comes changes.
4. [ ] **Carry the layer beside the span.** Put the layer in the node's annotation, beside the span
   (`ast/specs/Lib.antt:31`, `ast/src/lib.rt:44`), as JuliaLowering's `SyntaxContext` does, and have
   `desugar` read it into `Name`. The RFC argues this route by reading only: "only the places that build
   a `Span` literal change", against 120 patterns over `sym` in `Desugar` and `Front`. Building it is
   what settles the route **[inferred]**.
   - Starts from: item 3.
   - Forecast: not in the RFC. At `4b500b9` a `Span` is built in a few places (`ast/src/lib.rt`,
     `lower/src/lib.rt`, `lower/specs/Desugar.antt:219,383`); two or three build cycles **[inferred]**.
   - **Done when:** `bazel build` proves `ast`, `lower`, `eval` and `cli` with the layer in the
     annotation, and the RFC states the sites changed against the `sym` route's 120 patterns.
5. [ ] **Retime the load-shaped benchmarks on a quiet machine.** Rerun `reviews/07/run.py` (the base
   report's two runs) and the four programs of `reviews/07/slice_a.py` in their three variants (parse,
   lower-only, full), in five interleaved rounds with the 1-minute load under 14. The review's medians
   were taken at load 11–77 (±20%). Say which of quick fix 14, quick fix 07 (`o3`) and #740's layers the
   binary has. Also time the parse of `Base.jl`'s whole include closure, which the RFC extrapolates to
   about 2 s from 16 µs a line (route **[inferred]**: the CLI's parse variant per file, or
   `syntax/driver`).
   - Starts from: `reviews/07/slice_a.py`, `reviews/07/run.py`.
   - Forecast: one build of `//crates/verne/cli/verne` and about an hour of timing **[inferred]**. RFC
     10's follow-up already timed stage 1's indexes on its spikes `c961b68` and `12af84d` (`a3k`: 0.26 s
     at O3, 0.61 s at dev level): cite those, or time `rfc/10`'s proved indexes if they exist by then.
   - **Done when:** the RFC's load-cost evidence and `reviews/07/README.md` §2 give quiet-machine medians
     with their load averages; "define grows fourfold per doubling" and "about 2 s in the parser for all
     of Base" are marked measured or corrected; and "under a second with linear defining" cites a
     measured number.
6. [ ] **Search Base for the macro-world difference.** List the differences between flisp lowering and
   JuliaLowering on old-edition code, from JuliaLowering's `compat.jl` and the macro-world probes
   (`reviews/07/probes/macro_world.jl`, `flisp.jl`). Then search `boot.jl` and `Base.jl`'s include
   closure at the tag for a macro whose body defines a method or global at expansion time (`eval`,
   `Core.eval`, `include`) that a later macro of the same top-level statement could read: the RFC says
   this "was not searched". While there, count the macros at the tag written for the 1.14 edition (the
   new `Syntax` kind, `macro_expansion.jl:232-278`) **[inferred]**. Julia probes only, in
   `reviews/07/probes/`.
   - Starts from: `reviews/07/probes/`, `research/probes/base/cnt2.jl`.
   - Forecast: not in the RFC; half a session, no build **[inferred]**.
   - **Done when:** the RFC's "Two lowerers" evidence lists each `compat.jl` difference with its
     `file:line`, and states how many of Base's top-level statements depend on flisp's macro world, with
     the script that counts them.

**Depends on:** items 2–4 on #740's last layer being on `main`: since `7f00e9a`, #740's layers have
edited `Desugar.antt`, `Scopes.antt`, `Front.antt`, `lower/src/lib.rt` and `lower/src/scopes.rt`, the same
lines. Item 1 on quick fix 01's corrected text, which rewrites the sentence beside it. Item 5 on nothing,
but its numbers change once quick fix 14 is on `main` (half of `a_dbl`'s define-time growth is that rescan,
by RFC 10's follow-up), and it uses RFC 10's follow-up if that has run first. Item 6 on nothing.

**Touches:** `docs/SPEC.md` (the lowering section); `lower/specs/Desugar.antt`, `lower/specs/Scopes.antt`,
`lower/src/lib.rt`, `lower/src/scopes.rt`, `lower/proofs/Front.antt`, and perhaps
`lower/proofs/Invariants.antt` (the loop invariants of `in_frame`, `lookup`, `top_global`, `has` and
`mem`, read as unchanged); for item 4, `ast/specs/Lib.antt`, `ast/src/lib.rt`, and wherever `eval`, `cli`
and the `ast`, `eval` and `lower` drivers build a span; `docs/frontier/reviews/07/` (scripts, probes,
results). Not `eval`'s specs, `Refine`, `Reval`, `dispatch` or `types`.

## Review: claims checked

Against `7f00e9a` (still `main`) and Julia 1.14.0-rc1 (`~/.juliaup/bin/julia +1.14.0-rc1`; sources from a
clean export of the tag). Probes are in `../reviews/07/probes/`.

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
