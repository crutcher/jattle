# RFC 07: A staged top level: expansion is evaluation, and names carry scope layers

> **Verdict: pending review.** Brief: [../reviews/07-staged-top-level.md](../reviews/07-staged-top-level.md).

*Scratch draft, 2026-12-23. Not a decision. Paths without a prefix are under `crates/verne/`; line numbers
at `7f00e9a`. Julia line numbers are at tag `v1.14.0-rc1`. Research behind it: the
[base](../research/base.md) report §2.2–2.5, R2, R4, R5, P2, P3, and the
[proofeng](../research/proofeng.md) report P2 item 4.*

## Context

Verne is Julia 1.14's core, written in Rattle (a verified language that looks like Rust), with specs and
proofs in AnTT. A horizon goal is to load upstream Julia `Base` rather than keep a prelude of its own
(#101).

Milestones involved (`docs/SPEC.md:244-256`):
- **M6 Types** and **M7 Functions and dispatch:** landing now (#740). They are still changing the
  lowering specs.
- **M11 Modules and the CLI:** `module`, `import`, `using`, `const`, `global`, the prelude in Julia, a
  REPL. A scope layer carries a module, so M11's module design meets hygiene.
- **M12 Metaprogramming:** `quote`, `Expr`, `eval`, `macro`, hygiene. Its epic (#31) says "`@generated`
  is out of scope and says so".

Code touched: the lowering specs in `lower/specs/` (`Desugar`, `Scopes`, `Lower`, `Reval`, `Run`), the
program driver `run::run_program`, SPEC.md's lowering claim, and the process state in
`eval/src/process.rt`.

## Problem

Macros aren't an M12 extra: Base needs them before almost anything else. The files Julia loads before
its compiler (`boot.jl` plus the `Base_compiler.jl` include closure) contain 1,525 macro calls, 41
distinct. Two consequences, best settled while M6 and M7 are still changing the lowering specs:

1. **Names.** `lower/specs` name variables as `List ℕ` (byte lists) throughout `Desugar`, `Scopes`,
   `Lower` and `Reval`. Hygiene needs `(name, layer)`, with a module in the layer, as JuliaLowering's
   `ScopeLayer {mod, escaped}`. Adding layers after closures, modules and keyword arguments land
   multiplies the rework.
2. **Claims.** A macro body can print, define globals and throw, so expansion is *evaluation*. SPEC's
   claim "`lower(tree)` returns exactly `specs.lower tree`", and "Total", stay true only of expanded
   trees.

Three smaller problems follow from loading Base:
- **`@generated`.** M12's "out of scope" isn't compatible with loading Base: non-scalar indexing reaches
  fully generated methods.
- **Two lowerers.** Upstream Base boots under the flisp lowerer, while Verne follows JuliaLowering.
- **Load cost.** Loading is mostly defining thousands of methods, and Verne's method and global lookup
  is linear.

## Evidence

**Verne today.**
- `docs/SPEC.md:159,162`: "`lower(tree)` returns exactly `specs.lower tree`" and "Total". *Rechecked.*
- `lower/specs/` is 2,401 lines of AnTT (`Desugar` 579, `Scopes` 467, `Lower` 703, `Reval` 448, `Run`
  170, `Lib` 32, `Lemmas` 2). Lines mentioning `List ℕ`: 56 in `Desugar`, 43 in `Scopes`, 19 in
  `Lower`, 13 in `Reval`. Examples: `Scopes.antt:33` (`has : List (List ℕ) → List ℕ → Bool`),
  `Scopes.antt:43-44,75` (assigned and declared names, bindings), `Reval.antt:76`
  (`invoke_r : List ℕ → …`). Some of these are type or function names rather than variables. *Rechecked
  (counts by `grep -c`); the proofs that depend on them were not counted.*
- `lower/specs/Run.antt:1-10`: the program run is already staged. Each top-level statement is
  desugared, "resolved with the globals that exist when it is reached", lowered and run by `eval_ir` in
  the process the earlier statements left. *Rechecked.*
- `lower/BUILD.bazel:15`: `lower` already depends on `//crates/verne/eval` in Bazel, so an
  expansion-calls-eval design creates no build cycle; the risk is in the proofs' design. *Rechecked.*
- `eval/src/process.rt:74-79,89-111`: a `Global` is a name and a binding kind, with no module and no
  world range; `Process` is `{globals, trace, defs, bodies}`. `process.rt:136-145`: `find` scans the
  globals linearly. *Rechecked.*
- `docs/design/world-age.md:44-46` models binding partitions (`[min, max] ↦ kind`); the code's globals
  have none. *Rechecked.*
- #31 lists "`@generated` is out of scope and says so". *Rechecked with `gh issue view`.*

**Julia's macros and hygiene** (source at the tag):
- `base/syntax.jl:3-27`: `mutable struct ScopeLayer` with `mod::Module` and
  `escaped::Union{Nothing, ScopeLayer}`, inside a `SyntaxContext` holding the layer. *Rechecked.*
- `JuliaLowering/src/macro_expansion.jl:5,9`: `MacroExpansionContext` carries one `world`, fixed for
  the lowering. `macro_expansion.jl:264`: each macro runs with `_invoke_in_world(ctx.world, …)`.
  *Rechecked; the base report cited line 115 for the call, which is wrong at the tag.*
- Macro counts in `boot.jl` plus the `Base_compiler.jl` closure: 1,525 calls, 41 distinct, led by
  `@doc` 506, `@nospecialize` 303, `@inline` 210, `@inbounds` 110, `@boundscheck` 47, `@eval` 29.
  *Rechecked by rerunning `research/probes/base/cnt2.jl`. It reads the Julia checkout's working tree,
  which differs from the tag in three `base/` files (`show.jl` among them), so the count may be off by a
  few.*

**`@generated`** (source at the tag, probes on 1.14.0-rc1):
- `f(x) = if @generated; :("gen") else "fallback" end; println(f(1))` prints `gen` by default and
  `fallback` under `--compile=min` and `--compile=no`. *Rechecked.* So an interpreter that always takes
  the `else` branch behaves as Julia's own interpreter mode does. The manual requires the two branches to
  behave identically.
- Fully generated methods: `base/multidimensional.jl:1032` (`_unsafe_getindex!`) and `:1071`
  (`_unsafe_setindex!`), which non-scalar multidimensional indexing reaches. *Rechecked (the
  definitions); reachability is the base report's reading of names and signatures, not traced.*
- `src/method.c:854`: while a generator runs, the task's world is set to the method's
  `primary_world`. *Rechecked.*
- The 1.14 sysimage has 20 methods with a generator among 11,292 in Base and Core, and the
  `Base_compiler.jl` prefix has only the optional kind. *The count rechecked with `cnt2.jl`; the prefix
  claim is from the base report, unchecked.*

**Two lowerers.** `base/Base_compiler.jl:416` includes `flfrontend.jl` (the flisp lowerer).
JuliaLowering is included and activated only near the end of `base/Base.jl` (lines 333-334). So upstream
Base is written and tested against flisp's lowering. *Rechecked.* The differences between the two were
not enumerated.

**Load cost.** From the base report, *unchecked* (single runs of the `verne` binary built 2026-12-23,
not checked against HEAD; generator in `research/probes/base/gen.py`):
- `Base.jl`'s include closure has about 8,400 top-level statements: about 5,700 function definitions,
  about 1,200 `@doc`, 422 `const`, 205 types, 56 top-level `for`, 60 bare calls. So loading is mostly
  defining.
- 1,000 / 4,000 / 8,000 methods of one function (plus 100 calls) took 0.45 / 3.4 / 11.9 s;
  4,000 / 8,000 / 16,000 one-method functions took 0.38 / 1.08 / 3.7 s. Definition is quadratic per
  function, over one table shared by all functions.
- Julia's image code (`src/staticdata.c`, 4,795 lines, plus `staticdata_utils.c`, 1,108) is mostly
  about raw pointers, native code and incremental images, which Verne doesn't have.

**The literature** (from the base report, abstracts or [memory], unchecked): Flatt's *Binding as Sets
of Scopes* (POPL 2016) is more general than Julia's parent-linked layer chain. Flatt's *Composable and
Compilable Macros* (ICFP 2002) explains phase separation, which Julia deliberately doesn't have: a macro
sees the module's current run-time state. Procedural macros that run arbitrary code have no hygiene
theorem as strong as those for pattern macros.

## Proposal

1. **`abbrev Name` now.** Bytes today, used wherever a variable name is meant. Byte lists stay for
   printing only. Later `Name = {bytes, layer}`, with `layer = {module, escaped : Option layer}`. Model
   Julia's parent-linked layer chain, not Racket's scope sets.
2. **Expansion is interpreter work:**
   `expand : Fuel → Process → Tree → Outcome (Tree × Process)`, pinned to the lowering's world, as
   JuliaLowering pins it.
   - `lower : (KnownBindings, ExpandedTree) → IR` stays pure, total and proved, as now.
   - The program claim becomes "`run_program` refines `specs.run`", where `run` folds expand, resolve,
     lower and eval over the top-level statements. The implementation already does this per statement
     (`lower/specs/Run.antt`).
   - Termination moves to fuel. "Total" stays true of `lower`, not of `expand`.
   - Give `lower` an abstract "expand" parameter with stated laws, rather than a dependency on `eval`, so
     `lower`'s proofs don't import the evaluator state.
3. **`Expr` macros first.** That is what Base uses. Treat the metadata macros (`@inline`,
   `@nospecialize`, `@inbounds`, the `@assume_effects` family) as Base's own definitions once macros
   work, not as special cases in Rattle.
4. **Reword M12's `@generated` line.**
   - **Optionally generated** (`if @generated … else … end`): take the `else` branch, as Julia's
     interpreter mode does.
   - **Fully generated:** a macro-like evaluation at the method's `primary_world`, with argument types as
     values, lowering the returned `Expr` as the body. Observable effects in a generator are refused, not
     given a defined count.
5. **Watch the lowering mismatch.** Enumerate the differences between flisp lowering and JuliaLowering
   before loading Base.
6. **Measure load cost before building a system image.**
   - Fix lookup complexity under unchanged contracts first (RFC 10).
   - Keep Verne's state first-order (no host closures or addresses in values), so a snapshot stays cheap
     to add later.
   - Snapshot `Process` only if a slice-A-shaped load (about 3,000 statements) still takes more than
     about a second. The claims would be `decode (encode p) = some p`; `decode` is total and yields only
     well-formed states; and running `Q` from the image equals running `P; Q`, given `P`'s trace is
     empty. Anything that reads the environment (paths, time, RNG seed) runs after load, as Julia's
     `__init__` does.

## Alternatives

- **Rename to fresh byte names instead of layers.** Simple, but printing an `Expr`, `@__MODULE__` and
  error messages expose the renaming.
- **Special-case Base's macros in Rattle.** Works for a prelude; doesn't scale to loading upstream.
- **Phase separation (Racket).** Julia deliberately doesn't separate phases, so it would change
  behaviour.
- **Copy `staticdata.c`'s image design** (about 5,900 lines). It solves raw-pointer, native-code and
  incremental-image problems that Verne doesn't have.
- **Compile the prelude into the binary as `CodeInfo` literals.** Saves parsing and lowering only; the
  measured cost is in defining.

## Experiment

Two spikes, one session each.

1. **The `Name` abbreviation in `lower/specs`,** then make it a record with a unit second field and
   count the proofs that break. That number is the late-change cost.
   - *Supports deciding now:* the record change breaks many proofs (each a cost that grows as M7's
     closures and keyword arguments add forms), while the abbreviation itself is cheap.
   - *Refutes the urgency:* the record change breaks few proofs, because the specs already go through a
     few helpers. Then `Name` can wait for M12 at little extra cost.
2. **Load-shaped benchmarks:** generated files shaped like slice A (about 3,000 statements, about 6,000
   methods, skewed table sizes, like Julia's: `Core.kwcall` 1,206 methods, `iterate` 288, `show` 258),
   with time split into parse, lower and define.
   - *Supports "measure, fix lookup, no image yet":* the load is dominated by lookup and fits in a few
     seconds once lookup is fixed.
   - *Refutes it:* parse or lower dominate, or the load stays far above a second after lookup is fixed.
     Then the image moves earlier.

## Decide by

- **`Name`: now,** while M6 and M7 (#740) are still changing the lowering specs. Cost now: an
  abbreviation and discipline. Cost later: a sweep of the largest specs and their proofs after closures
  and modules.
- **The staged claim and `expand`'s shape: before M11,** since the prelude may need macros and modules
  bring layers. Before M12 at the latest.
- **`@generated` wording: whenever #31 is next edited.** Low cost either way.
- **Load cost:** measure under T4 (#243) before anyone builds an image.

## Open questions

- Are macros needed before the M11 prelude is written? Should the prelude be written in Base's style,
  so it can be replaced file by file?
- Does M11's module design take `(module, name) → binding partitions` in one step?
  `docs/design/world-age.md` models partitions; the code's globals have none.
- What startup time is acceptable? Must a run without an image give identical output? (It should.)

## Related proposals

- **RFC 10, Performance runway:** a staged plan to make Verne faster without weakening contracts. Its
  stage 0 fixes the linear lookups this RFC wants fixed before any image.
- **RFC 11, Proofs about programs:** a program logic over `reval` and Verne's specs as a published
  semantics. It needs the staged top-level claim to say what a whole program means.
- **RFC 04, Reference semantics and coverage:** names `eval_ir` as the reference and wants refinement to
  cover every form. It suggests translation validation may suit macro expansion.

## Would become

Amendments to SPEC.md's lowering claim and to M12 (#31: macros move earlier, `@generated` reworded); an
issue for `Name` under M7 or T2; and a load-cost benchmark under T4 (#243).
