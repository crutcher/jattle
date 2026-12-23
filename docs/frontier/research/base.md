> **Research report, stream "base".** Written 2026-12-23 by a Sonnet research agent, read-only against `main` at `7f00e9a`, and kept as written. Claims marked **[memory]** or **[inferred]** were not checked. The proposals in `../rfcs/` say which claims were rechecked. Paths into the agent's scratch folder now live under `probes/base/`, scripts only: large outputs and downloaded papers were left out.
>
> **Errata (2026-12-23).** `_invoke_in_world(ctx.world, …)` is at JuliaLowering's `macro_expansion.jl:264` at `v1.14.0-rc1`, not `:115` (cited in §2).

# Loading upstream Base: inference as semantics, `@generated`, macros during lowering, bootstrap cost

Marks: unmarked means read or run this session; **[memory]** means my own knowledge, not reopened; **[inferred]** means my conclusion. `julia/` is a Julia checkout at v1.14.0-rc1; `verne/` is this repository. "Ran" means `julia +1.14.0-rc1`.

## Bottom line

1. **Julia's inference is part of observable behaviour, and more so than #103 recorded.** It decides element types of empty results, and of some non-empty ones (`accumulate`). Its answer depends on heuristics such as the number of methods in a table. A small independent inference cannot match it except on a stated fragment, and must refuse outside it.
2. **Macros are a prerequisite of loading Base, not an M12 extra.** The files Julia loads before the compiler contain about 1,500 macro calls. Verne's specs name variables as `List ℕ`, which cannot express hygiene.
3. **Bootstrap speed is mostly a data-structure problem, not an interpreter problem.** A system image is not needed yet, and Verne's state is unusually easy to snapshot.
4. **`@generated` is a smaller obstacle than M12's wording suggests for the first slices,** but it blocks array slicing once `multidimensional.jl` loads.

## 1. Where Verne stands

- **Goal.** SPEC.md "Horizon goals": load or port upstream `Base`; until then a small prelude of its own (`docs/SPEC.md`). M11 (#30) plans that prelude. #101 is the horizon issue.
- **Survey done.** #103 gives the bootstrap order, 65 builtins, 92 intrinsics, ~728 foreign symbols, and "slice A" (`boot.jl` plus the `Base_compiler.jl` prefix, ~33.6k lines, on 1.13.5). It already flags that `Base._return_type` decides output, offers two options (run `Compiler/` interpreted, or a tested Rattle subset) and defers the choice to M7 planning. I found no issue that records the decision (searched open issue titles only).
- **Macros and `@generated`.** M12 (#31) lists `macro`, hygiene, `eval`, and "`@generated` is out of scope and says so". #102 names JuliaLowering's `ScopeLayer` as the hygiene model.
- **Lowering.** `docs/SPEC.md` "Lowering": `lower(tree)` returns exactly `specs.lower tree`. The implementation is already staged: `run::run_program` desugars, resolves "with the globals that exist when it is reached", lowers and runs each top-level statement in turn (`crates/verne/lower/README.md`; `specs/Run.antt`). So lowering already takes an environment (`scopes::resolve(known, core)`).
- **State.** `Process { globals: Vec<Global>, trace, defs: Defs, bodies }` with `Defs { store: Vec<Node>, decls, table: Vec<Entry>, world: u64 }` (`crates/verne/eval/src/process.rt:89-113`). Globals are a flat list searched linearly (`process.rt:136-145`), with no module and no world range. `BindingKind` is `Assigned | Constant | Declared | Imported`.
- **World age.** `docs/design/world-age.md` models binding partitions `[min, max] ↦ kind`, and defers generated functions. The method table has `min`/`max` (`define.rt:80`); the globals list has no partitions.
- **Limits.** `FUEL = 1000000` steps per top-level statement (`crates/verne/cli/src/lib.rt:35`), call depth 100,000 (`eval/README.md`), and per-call fuel 2^32 (#664).
- **Prior cross-research** (#344): models world age as a ℕ with per-entry intervals, proposes a builtins table with effects as the place a `return_type` oracle would put rules (#350), and `CodeInstance`-shaped caches.

## 2. The frontier

### 2.1 Inference as semantics

**Where Base consults it** (grep of `julia/base`):

| Site | What it decides |
|---|---|
| `array.jl:821-831` `@default_eltype` → `_return_type(_iterator_upper_bound, …)` | comprehensions, `collect`, `map`; `set.jl:62,234,526`; `abstractdict.jl:644-646`; `abstractarray.jl:2953` (`stack`); `iterators.jl:1223`; `strings/io.jl:359` |
| `broadcast.jl:759,777` | empty broadcast |
| `accumulate.jl:39,118,293,456-491` (`promote_op`) | `cumsum`, `accumulate` element types, **non-empty included** |
| `reducedim.jl:1148,1221`, `slicearray.jl:47` | `findmin`-style arrays over dims, `eachslice` types |
| `iterators.jl:1590-1602` | approximate iterator types |
| `errorshow.jl:1584`, `lock.jl:743-987`, `threadingconstructs.jl:308` | error hints, `OncePer*` type parameters |

`Base._return_type` is `Compiler.return_type` (`Base_compiler.jl:411`). It runs `NativeInterpreter` in the caller's world (`Compiler/src/typeinfer.jl:2748-2768`).

**Ran** (the `map(x->x+1)`, `Real[]` comprehension, `g` and `error` rows gave the same output by default, with `--compile=min` and with `--compile=no`; the others were run in the default mode only):

| Program | Prints |
|---|---|
| `map(x->x+1, Int[])` | `Int64[]` |
| `[x>0 ? 1 : 2.0 for x in Int[]]` | `Real[]` |
| `[x for x in [1,2] if x>5]` | `Int64[]` |
| `map(g, Int[])`, `g` returns 1 or errors | `Int64[]` |
| `map(x->error(), Int[])` | `Union{}[]` |
| `map(h, Int[])`, `h(x)=f(Any[x][1])`, `f` has 3 methods | `Int64[]` |
| the same after adding `f(x::String)=4` | `Any[]` |
| `map(x->nest(x,3), Int[])`, `nest` wraps in a tuple recursively | `Tuple{Any}[]` |
| `map(w, Int[])`, `w` returns `(x,)` or `(x,x)` | `Tuple{Int64, Vararg{Int64}}[]` |
| `accumulate((a,b)->a>1 ? 1.5 : a+b, [1,2])` | `Union{Float64, Int64}[1, 3]` |
| `cumsum(Any[1,2])` | `Any[1, 3]` |

Non-empty `map` and `collect` take their type from the values (`array.jl:858-865`, `grow_to!` at `914-949`), so inference mostly shows on empty results. `accumulate` is the exception.

**What the literature and Julia say.**
- `promote_op`'s docstring says the result "is merely an upper bound", depends "on the exact Julia version used, packages loaded, and command line options", and that packages must not rely on it (`promotion.jl:547-556`). So Julia itself does not promise these outputs. Verne's "observably the same" goal does.
- `max_methods = 3` (`Compiler/src/Compiler.jl:147`), `max_union_splitting = 4` and tuple depth 3 (`Compiler/src/types.jl:305-398`). `Base.Experimental.@max_methods` changes it per module or function (`base/experimental.jl:138-156`).
- Pelenitsyn et al., *Type Stability in Julia* (OOPSLA 2021, DOI 10.1145/3485527) model compilation with an inference function they leave abstract **[memory]**. I know of no formal specification of Julia's inference; this is **[memory]** and a negative I could not establish.

**Other implementations.** JuliaInterpreter.jl runs inside Julia, so `_return_type` calls reach the host compiler **[inferred; its `construct.jl` falls back to `Compiled()` native dispatch]**. A web search surfaced SubsetJuliaVM, a Rust interpreter of a Julia subset ([Discourse](https://discourse.julialang.org/t/subsetjuliavm-a-julia-subset-execution-environment-for-ios-and-web/134814)). I found nothing on how it handles empty-result element types, and did not read its source.

**Three facts that constrain the design [inferred]:**
- The answer is a function of the whole method table. With Verne's small prelude, `+` has a few methods and Julia's has 157, so an exact algorithm over different tables gives different answers. Exactness is only reachable for calls whose tables match Julia's: user functions and builtins, or after loading upstream Base.
- Running `Compiler/` (25k lines) interpreted needs structs, parametric types, closures, `IdDict` and reflection builtins, so it comes after M9-M11, while empty comprehensions arrive with M8.
- A "sound upper bound" oracle is easy to prove and wrong to observe: `Any[]` is sound and Julia prints `Int64[]`.

### 2.2 `@generated`

Two different things share the macro (`expr.jl:1326-1345`).
- **Optionally generated** (`if @generated … else … end`): `ntuple(f, Val(N))` and `fill_to_length` (`ntuple.jl:67,78`), `NamedTuple` constructors (`namedtuple.jl:125,137,332,449`), `evalpoly` (`math.jl:76,101`), `hvncat_fill!` (`abstractarray.jl:2552`), `allequal` (`set.jl:673`), `combinatorics.jl:48`, `multidimensional.jl:1206`.
- **Fully generated**: `multidimensional.jl:1032,1071` (`_unsafe_getindex!`/`_unsafe_setindex!`, i.e. non-scalar multidimensional indexing), `1383-1771` (BitArray paths, `permutedims!`, `_unique_dims`).

The 1.14 sysimage has 20 methods with a generator out of 11,292 in Base and Core (ran). The `Base_compiler.jl` prefix has only the optional kind (every full generator the grep found is in `multidimensional.jl`, which `Base.jl` loads).

**Ran:** `f(x) = if @generated; :("gen") else "fallback" end` prints `gen` by default and `fallback` under `--compile=min` and `--compile=no`. So a pure interpreter that always takes the `else` branch behaves as Julia's own interpreter mode does. The manual requires the two branches "to behave identically" and says the choice is up to the compiler ([manual](https://docs.julialang.org/en/v1/manual/metaprogramming/)). User code that breaks that rule would differ from default Julia.

**Spec for full generators.** The manual's rules: the generator must be pure, may not mutate or observe non-constant global state, may only call functions defined before it, and cannot define closures; caching and how often it runs are undefined (same page). `jl_code_for_staged` sets the task's world to the method's `primary_world` while running it (`src/method.c:854`). So a spec is: on the first call with a tuple of argument *types*, evaluate the generator body at world `primary_world(m)`, with types as values; lower the returned `Expr` as the method body; run it. Because purity is not enforced, the spec should reject observable effects in a generator (a write to the trace or a global write is `Unsupported`) rather than define how often they happen. JuliaLowering's version is `lower_generated_code` (`JuliaLowering/src/runtime.jl:240-300`), which runs the generator like a macro.

The multi-stage programming literature (MetaML, Taha and Sheard) types staged code **[memory]**; it does not help here, since Julia's generators are untyped `Expr` builders.

### 2.3 Macros during lowering

**JuliaLowering's structure.**
- `expand_forms_1(ctx, ex, world, recursive)` is the first pass, before desugaring and scope resolution (`eval.jl`, `lower_step`; `macro_expansion.jl`).
- The world is fixed once per lowering (`MacroExpansionContext.world`), and each macro runs with `_invoke_in_world(ctx.world, …)` (`macro_expansion.jl:115`).
- Finding the macro may evaluate arbitrary code (`jl_toplevel_eval`), with an explicit TODO that the world age there is wrong (`macro_expansion.jl:35-54`).
- Hygiene is `ScopeLayer{mod, escaped}` inside a `SyntaxContext{layer, unexpanded, edition, internal}` (`base/syntax.jl:1-30`); names resolve by (name, layer) (#102).
- Lowering is incremental: `lower_step` yields `:begin_module`, `:thunk` or `:done`, and the caller evaluates between steps. `:toplevel` children are expanded one at a time, so a later child sees an earlier child's definitions.
- **Base is not lowered this way while it boots.** `Base_compiler.jl:416` includes `flfrontend.jl` (the flisp lowerer), and JuliaLowering is included and activated only near the end of `Base.jl` (lines 333-334). Upstream Base is therefore written and tested against flisp's lowering, while Verne follows JuliaLowering **[inferred consequence]**.

**Literature.**
- Flatt, *Composable and Compilable Macros: You Want It When?* (ICFP 2002, DOI 10.1145/581478.581486; [pdf](https://users.cs.utah.edu/plt/publications/macromod.pdf), abstract read): when compile-time and run-time values mingle, programs cannot be parsed or compiled without running them; MzScheme separates phases. Julia deliberately does not separate them: a macro sees the module's current run-time state.
- Flatt, *Binding as Sets of Scopes* (POPL 2016, DOI 10.1145/2837614.2837620; [page](https://users.cs.utah.edu/plt/scope-sets/)): identifiers carry sets of scopes and a binding applies by subset. Julia uses a parent-linked layer chain, which is simpler. Verne should model Julia's, not scope sets **[inferred]**.
- Herman and Wand, *A Theory of Hygienic Macros* (ESOP 2008), and Adams, *Towards the Essence of Hygiene* (POPL 2015, DOI 10.1145/2676726.2677013), give formal hygiene conditions **[memory]**. Both address pattern or restricted macros; procedural macros running arbitrary code have no comparably strong theorem **[memory]**.
- CakeML's `Eval` (Sewell et al., *Cakes That Bake Cakes*, PLDI 2023, DOI 10.1145/3591266) is the closest verified precedent for compile-and-run inside a running verified program ([record](https://research.chalmers.se/publication/536303); abstract-level only).

**What claims can hold for a staged pipeline [inferred]:**
- Keep `lower : (KnownBindings, ExpandedTree) → IR` pure, total and proved as now.
- Expansion is evaluation: `expand : Fuel → Process → Tree → Outcome(Tree × Process)`, part of the interpreter spec, because a macro body can print, define globals and throw.
- `lower(tree)` as SPEC states it is then true only of macro-free trees. The program-level claim becomes `run_program` refines `specs.run`, where `run` folds expand, resolve, lower, eval over the statements.
- Termination moves to fuel. "Total" stays true of `lower`, not of `expand`.

### 2.4 Bootstrap cost

**Static size** (parsed this session by following literal `include`s; `@eval` loops not expanded, computed include paths not followed):

| Set | Top-level statements | Lines |
|---|---|---|
| `boot.jl` + `Base_compiler.jl` closure | ~3,000 | ~35,100 |
| plus `Base.jl` closure | ~8,400 | ~120,000 |

Of the ~8,400: ~5,700 function definitions, ~1,200 `@doc`, 422 `const`, 205 types, 56 top-level `for` (mostly `@eval` loops), 60 bare calls. Load time is mostly defining, not computing. About 6,000 methods in the running sysimage come from slice-A files; `Core.kwcall` is the largest table (1,206 methods), then `iterate` (288) and `show` (258). The world counter is 44,554 at startup.

**Measured on the built `verne` binary** (`bazel-bin/crates/verne/cli/verne/verne`, dated 2026-12-23; I did not check it matches HEAD):

| Workload | Time |
|---|---|
| `while` loop over two globals, 50,000 iterations | 0.23 s (~4.6 µs/iteration) |
| the same, 200,000 iterations | out of fuel at 0.29 s |
| 4,000 / 8,000 / 16,000 one-method functions | 0.38 / 1.08 / 3.7 s |
| 1,000 / 4,000 / 8,000 methods of **one** function (+100 calls) | 0.45 / 3.4 / 11.9 s |

Julia with `--compile=no` ran the 200,000 loop in 0.23 s including startup, so Verne is within roughly an order of magnitude of Julia's own interpreter.

**Estimate [inferred]:** slice A's definitions cost seconds, not minutes (one to ten), dominated by linear search and per-insert work, with little code executed at load. This ignores modules, parametric signatures and specificity among `where` methods, which will cost more per insert than anything measured here. It excludes `Compiler.bootstrap!()` (`Compiler/src/bootstrap.jl`), which infers the compiler's own functions so they can be compiled; an interpreter should skip it, and interpreting it could take very long (unmeasured).

**Julia's image** (`src/staticdata.c`, 4,795 lines; `staticdata_utils.c`, 1,108): a heap dump with relocation lists, "uniquing" of types and singletons shared across images, type "recaching" and world revalidation (`staticdata.c:415-417, 573, 839, 1757ff`). Nearly all of that complexity comes from raw pointers, native code and *incremental* (package) images. Verne's definitions are index handles into vectors with no pointers or native code, so a whole-state snapshot needs none of it **[inferred]**.

Verified serialisation exists: EverParse and PulseParse prove parser and serialiser inverse ([MSR](https://www.microsoft.com/en-us/research/publication/everparse/)); Narcissus derives both from one format ([pdf](https://www.cs.purdue.edu/homes/bendy/Narcissus/narcissus.pdf)). I found nothing on verified interpreter heap images in one search.

### 2.5 World age and bindings during load

- `Base.jl:9` and `:345-350` call `delete_method` during bootstrap, and `sysimg.jl:141` calls `set_typeinf_world!`. `Base.jl:458` and `sysimg.jl:35-38` rely on explicit `@Core.latestworld` after wrapped `include`.
- Inference runs in its own frozen world (`bootstrap.jl`, `invoke_in_world(… jl_typeinf_world …)`), while `return_type` called by user code uses the caller's world (`typeinfer.jl:2750`). So the element type of an empty `map` can differ between an old-world frame and a new one **[inferred, not probed]**.
- Generators run at the method's world (above); macros at the lowering's world.
- `world-age.md` already covers partitions, `latestworld` placement and backdated constants. Its gap for this stream: Verne refuses backdated-const reads; whether Base's bootstrap performs any is unverified and would stop the load.

## 3. Far-out risks, ranked

### R1. Element types that only Julia's inference can produce
- **What goes wrong:** M8's `collect` needs an element type for empty input. Any local choice (`Any[]`, `Union{}[]`, a naive join) prints differently from Julia, silently. SPEC requires unsupported programs to fail clearly, "never with different behaviour".
- **Bites:** M8 (#27), again at M9, M11 and Base loading.
- **Decision:** how `specs` defines `collect` of an empty generator. If the element type is baked in as ad-hoc rules inside the collection code, every later change reopens those proofs. A single named function `specs.infer : Defs × World × Fn × Types → Option Type` keeps them stable.
- **Cost:** now, one interface plus a refusal. Late, rewriting M8/M9 specs and the conformance expectations.
- **Confidence:** high that it is observable (ran); medium on the cost of retrofit.

### R2. Names are bytes, and the program claim assumes no expansion
- **What goes wrong:** hygiene needs identifiers to be (name, layer) with a module. `lower/specs` uses `List ℕ` for names throughout (`Desugar.antt`, `Scopes.antt`, `Lower.antt`, `Reval.antt`; ~2,400 lines of spec across `lower/specs`, plus proofs). Adding layers after closures, modules and kwargs land multiplies the rework. Also two evaluators (tree `Eval` and lowered `EvalIr`) would each need expansion.
- **Bites:** M12, and earlier for Base loading: 1,525 macro calls with 41 distinct macros in the `boot.jl` + `Base_compiler.jl` closure (`@doc` 506, `@nospecialize` 303, `@inline` 210, `@inbounds` 110, `@eval` 29).
- **Decision:** the identifier type in the core tree, now, while M6/M7 are still changing it; and M11's module design, since a layer carries a module.
- **Cost:** now, an abbreviation and discipline. Late, a sweep of the largest specs and their proofs.
- **Confidence:** high.

### R3. Global and method lookup are linear and unpartitioned
- **What goes wrong:** `find`/`assign` scan one `Vec` with no module and no world range (`process.rt:136-214`); method definition is quadratic per function (measured). Modules and binding partitions change the *model*, not just the speed: redefinition of a `const`, `struct` replacement and `invoke_in_world` need `[min,max]` on bindings, which `world-age.md` designs and the code lacks.
- **Bites:** M11 (modules, `const`), Base loading (thousands of globals, many modules).
- **Decision:** whether M11 introduces modules as `(module, name) → partition list` in one step.
- **Cost:** speed can be fixed late under the same contracts; the binding model cannot without touching every proof that reads a global.
- **Confidence:** high on the facts, medium on the ranking.

### R4. Upstream Base is written for flisp lowering; Verne follows JuliaLowering
- **What goes wrong:** where the two differ, loading Base fails or behaves differently, and Verne's reference behaviour for `include`d files (JuliaLowering, per `world-age.md`) is not what built Base. 1.14 also has syntax "editions" (`base/syntax.jl`, `macro_downgrade_error` at `macro_expansion.jl:68-80`).
- **Bites:** Base loading; possibly M12 (old-style `Expr` macros, which Base uses, versus new `Syntax` macros).
- **Decision:** M12 should implement `Expr` macros first.
- **Confidence:** medium-low: I did not enumerate differences.

### R5. Full generators block ordinary array code
- **What goes wrong:** `A[1:2, :]` and `permutedims` reach `@generated` methods (`multidimensional.jl:1032,1071,1692`) once upstream `multidimensional.jl` loads. "Out of scope" then means arrays stop at one dimension, or Verne overrides those methods with its own (a divergence to track per release).
- **Bites:** Base loading beyond slice B (`Base.jl` group 7).
- **Decision:** M12's wording. Say "optionally generated: the fallback branch is taken; fully generated: not yet", not "out of scope".
- **Cost:** low either way; a generator is one macro-like evaluation plus a lowering.
- **Confidence:** high on the sites, medium on reachability (read from names and signatures, not traced).

### R6. Fuel and world limits are not sized for loading
- **What goes wrong:** 1,000,000 steps per statement is exhausted by a 200,000-iteration loop today. A large `@eval` loop or table-building statement in Base would end `RanOut`. `define.rt:77` also caps handles and bodies at 2^32 (not a practical limit).
- **Bites:** M11 (`include`), Base loading; also ordinary user programs now.
- **Cost:** a constant change and #664.
- **Confidence:** high.

## 4. Proposals

### P1. RFC: Inference is a specified, partial function; refuse what it cannot answer

**Problem.** Element types of some results are whatever Julia 1.14's inference says.

**Proposal.**
- Add one spec, `specs.infer : Defs → World → Callee → ArgTypes → Option Type`. Every place that needs `return_type` calls it. `none` becomes `Unsupported`.
- Stage 1 fragment: `f isa Type` (already inference-free, `array.jl:824`); builtins on concrete types, as data in #350's builtins table; straight-line methods with one applicable method per call. Branches join by `promote_typejoin_union`. Anything with a loop-carried type change, recursion, more than 3 matching methods, `Any`-typed arguments or a user table that differs from Julia's returns `none`.
- Conformance: a generator of programs, each answer compared with `Base.infer_return_type`/the printed eltype under the reference Julia. A `some T` that differs from Julia is a failure; `none` is allowed.
- Stage 2, after upstream Base loads: run `Compiler/` interpreted as a second implementation, and keep the fragment as a fast path tested against it.

**Alternatives.** (a) Run Julia's Compiler only: exact by construction, but needs most of M6-M11 first, is pinned per release, and is probably slow interpreted. (b) Soundness-only oracle: provable, but prints differently, which breaks the main goal. (c) Always refuse empty results: a fine first step, and what stage 0 should be. (d) ADR 0001 style "do the correct thing": Julia is not proven wrong here; it declines to specify.

**Cost now:** one interface and a refusal before M8. **Saves:** M8/M9 collection specs never embed inference rules.

**First step (one session).** Write the probe corpus (the table in §2.1 plus ~100 generated cases), and measure how many the stage 1 rules answer and whether any answer differs. Outcome: a number that says whether the fragment is worth building.

**Open questions.** Is a refusal acceptable for `[f(x) for x in empty]` with a non-trivial `f`? Is a documented divergence (`Any[]`) preferred over refusal, given that SPEC forbids it? Does the reference get pinned to 1.14.0's Compiler specifically?

### P2. RFC: A staged top level, and names that can carry a scope layer

**Problem.** Base needs macros before almost anything else; hygiene and staging change identifier and claim shapes.

**Proposal.**
- Now: define `abbrev Name` in the specs (bytes today) and use it wherever a variable name is meant; keep byte lists for printing only. Later `Name = {bytes, layer}`, with `layer = {module, escaped : Option layer}` as `base/syntax.jl`.
- Spec `expand` as interpreter work: `expand : Fuel → Process → Tree → Outcome(Tree × Process)`, pinned to the lowering world. Keep `lower` pure over expanded trees; restate SPEC's lowering claim that way.
- Implement `Expr` macros (what Base uses) first. Treat the handful of metadata macros (`@inline`, `@nospecialize`, `@inbounds`, `@assume_effects` family) as Base's own definitions once macros work, not as special cases.
- `if @generated`: take `else`. Full `@generated`: a macro-like evaluation at `primary_world`, effects refused.

**Alternatives.** Scope sets (more general than Julia needs); renaming to fresh byte names (simple, but printing an `Expr`, `@__MODULE__` and error messages expose it); special-casing Base's macros in Rattle (works for a prelude, not for loading upstream).

**Cost now:** a rename in `lower/specs` and proofs. **Saves:** a much larger sweep after closures and modules.

**First step (one session).** Spike the `Name` abbreviation in `lower/specs` and count the proofs that break when `Name` is made a record with a unit second field. That number is the cost of the late change.

**Open questions.** Are macros required before the M11 prelude is written? Should the prelude be written in the subset of Base's style so it can be replaced file by file?

### P3. RFC: Measure load cost first; snapshot the `Process` only when it passes a threshold

**Problem.** Loading Base on every run may be too slow, and an image adds trusted surface.

**Proposal.**
- Track a synthetic "load" benchmark under #243: N functions, M methods on one function, K globals, macro calls.
- Fix lookup complexity under unchanged contracts first (hashed or sorted index for globals and per-function method lists).
- If slice A still takes more than about a second, add a snapshot: a canonical prefix-coded encoding of `Process` (globals, `Defs`, bodies, later the heap as the handle map). Claims: `decode(encode(p)) = some p`; `decode` is total on any bytes and yields only well-formed states; and running `Q` from the image equals running `P; Q`, given that `P`'s trace is empty.
- No pointers, relocations, incremental images or native code. Version the header with a hash of the Verne build and the Base sources. The image is built by `verne` itself, so it is derived data, never checked in as truth.
- Anything that depends on the running process (environment, paths, time, RNG seed) must run after load, as Julia's `__init__` does **[memory]**.

**Alternatives.** Compile the prelude into the binary as `CodeInfo` literals (saves parse and lower only); fork a warm server (not portable); copy `staticdata.c`'s design (solves problems Verne lacks).

**Cost now:** keep `Process` first-order (no host closures or addresses in values), which it is today. **Saves:** the option stays cheap.

**First step (one session).** Run the existing binary on generated files shaped like slice A (~3,000 statements, ~6,000 methods, skewed table sizes), and split time into parse, lower and define. Outcome: whether load cost is a problem at all, and where.

**Open questions.** What startup time is acceptable? Must a `verne` run without an image give identical output (it should)?

## Not verified

- Whether the binary I timed matches HEAD. Timings are single runs.
- Bootstrap time is an estimate; nothing loads Base on Verne. `Compiler.bootstrap!()` cost interpreted is unmeasured.
- Statement and line counts follow literal includes only; #103's counts (1.13.5) are the fuller ones.
- Differences between flisp and JuliaLowering were not enumerated.
- Which user programs reach each full generator was not traced.
- World-dependence of `return_type` results was read, not probed.
- Literature marked [memory], and papers for which I read only abstracts or contents pages (scope sets, CakeML Eval).
- SubsetJuliaVM's handling of inference.

## Sources

- Julia 1.14.0-rc1 source: `base/{array,promotion,broadcast,accumulate,reducedim,iterators,expr,ntuple,namedtuple,math,set,abstractarray,multidimensional,Base_compiler,Base,sysimg,syntax,experimental}.jl`; `Compiler/src/{Compiler,types,typeinfer,tfuncs,bootstrap}.jl`; `JuliaLowering/src/{macro_expansion,eval,runtime}.jl`; `src/{interpreter.c,method.c,staticdata.c,staticdata_utils.c}`.
- Verne: `docs/SPEC.md`, `docs/design/world-age.md`, `crates/verne/{lower,eval,base,cli}`; issues #30, #31, #101, #102, #103, #243, #344, #664.
- [Julia manual, Metaprogramming](https://docs.julialang.org/en/v1/manual/metaprogramming/)
- [Flatt 2002](https://users.cs.utah.edu/plt/publications/macromod.pdf); [Binding as Sets of Scopes](https://users.cs.utah.edu/plt/scope-sets/)
- [Cakes That Bake Cakes](https://research.chalmers.se/publication/536303)
- [EverParse](https://www.microsoft.com/en-us/research/publication/everparse/); [Narcissus](https://www.cs.purdue.edu/homes/bendy/Narcissus/narcissus.pdf)
- [JuliaInterpreter.jl construct.jl](https://github.com/JuliaDebug/JuliaInterpreter.jl/blob/master/src/construct.jl); [SubsetJuliaVM](https://discourse.julialang.org/t/subsetjuliavm-a-julia-subset-execution-environment-for-ios-and-web/134814)
