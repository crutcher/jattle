> **Research report, stream "heap".** Written 2026-12-23 by a Sonnet research agent, read-only against `main` at `7f00e9a`, and kept as written. Claims marked **[memory]** or **[inferred]** were not checked. The proposals in `../rfcs/` say which claims were rechecked. Paths into the agent's scratch folder now live under `probes/heap/`, scripts only: large outputs and downloaded papers were left out.

# Heap, identity, mutation and collection under refinement

Marking follows #344. Unmarked statements were read in the cited file, paper or page, or observed by running it. **[memory]** is from my own knowledge, not reopened. **[inferred]** is my own conclusion. **[abstract]** means only a search summary or abstract was read. Paths are under `crates/verne` unless stated.

## Answer first

- Keep the collector out of the spec. The spec heap only grows, and the implementation's model *is* that heap. Collection then has the contract `heap.new ≡ heap.old`, and no evaluator theorem changes shape **[inferred]**.
- That works only if two things are decided before the collector exists: **where roots live** and **how handles are numbered**. Today the roots of a suspended caller are not in the state the callee runs on, so no collector written against today's `Machine` could be correct **[inferred from code]**.
- Put the heap in `Process`, not in `Machine` or `State`. `Process` is already the one thing shared by `eval_ir`, `reval`, the CLI and the lowering proofs.

## 1. Where Verne stands

**No object heap exists.** `docs/SPEC.md` lists `crates/heap` ("The object store, value layout and the garbage collector", SPEC.md:105), but there is no such crate.

**Values are immutable trees.** `base/specs/Lib.antt:20-45` and `base/src/values.rt:12-31`: `Value` is int, float, bool, nothing, tuple, range, function, typ, instance. An immutable struct instance holds its fields by value. `===` is `identical` (`base/specs/Lib.antt:71-81`), a structural recursion with no state argument. Printing (`print_value`, `eval/specs/Builtins.antt:528`) and builtins (`call_full : List ℕ → List Value → Outcome`, `Builtins.antt:846`) are functions of values only. Strings are decided as immutable values before the heap (#741, #744).

**State.** `Process = {globals, trace, defs, bodies}` (`eval/specs/Process.antt`). `eval_ir` runs on `Machine = {frame, process, world}` (`eval/specs/EvalIr.antt`, "The machine"). The tree evaluator has its own `State = {globals, trace, defs}` (`eval/specs/Eval.antt:51`). `lower`'s `reval` uses `RState = {locals, process}` (`lower/specs/Reval.antt`).

**The one handle store that exists** is the type store (`Defs.store : List Node`, `u32` handles, append-only, checked against `2^32` in `EvalIr.antt`). `types/specs/Layout.antt:18-45` already computes size, alignment, pointer count and offsets, which is what a marker needs.

**How tightly the proofs hold the state.**
- `eval_ir`'s functions ensure `m.new ≡ (spec.…).1`, exact equality of the whole machine (`eval/src/eval_ir.rt:313-315, 519-521, 603-604, 846-848`).
- The lowering refinement relates the two semantics by `Agree m s = (Machine.process m ≡ rv.RState.process s) × …` (`lower/proofs/Refine.antt:101`). Process equality is propositional. `Refine.antt` is 5,078 lines and `Front.antt` 2,217.
- The property tests compare globals and traces by `==` (`lower/src/lower_tests.rt:688-702` and `reval_agrees_on` below it).

**Planned.** #27 (M8): "a finite map from handles to objects and the validity invariant", roots "interpreter frames, globals, method tables", mark and sweep, `Vector{Any}` first with builtin `push!`/`pop!`/indexing, finalizers out of scope. #27 says earlier milestones "allocate in the store without collecting". #344 noted that hash-consed types need a heap or a separate type store; the separate store was built (#354). #103 lists the `Memory` builtins that upstream `Base` needs (`memorynew`, `memoryrefnew`, `memoryrefget`, `memoryrefset!`, …) and `eqtable` (IdDict) as C runtime calls.

**SPEC.md's heap claims** (SPEC.md:198-205):
1. "Every handle that is reachable from the roots names a live object whose layout matches its type."
2. "Reads and writes act on the model as map lookup and update."
3. "A collection leaves the model unchanged on everything reachable from the roots."

Claim 3 is the problem. If the model is the physical map and collection removes entries, the model changes, so every `m.new ≡ spec` contract above fails after a collection. The alternative is to replace equality by "agrees on the reachable part", and then that relation has to be a congruence for every function of the evaluator, and carried through `Refine.antt` **[inferred]**. Claim 3 as written pushes the collector into every client proof.

## 2. The frontier

### 2.1 How verified systems keep the collector out of client proofs

| Work | Where the collector appears | What clients see |
|---|---|---|
| Myreen, VSTTE 2010 | Level L1: GC is a relation on `(heap, roots)`: `filter` to the reachable part, then `rename` by an address bijection. L2 to L5 refine it down to ARM/x86/PowerPC | Heap isomorphism on the reachable part. Proof sizes reported: about 300, 800 and 700 lines for L1/L2, L2/L3, L3/L4 |
| CakeML (Sandberg Ericsson et al., ITP 2017; JAR 2019) | In the semantics of `wordLang`, where `Alloc` applies the collector as a function of roots and memory. The source-side `dataLang` value `v` is related to heaps by `v_inv`, which is transported across any `gc_related` pair of heaps | `dataLang` and above have no addresses. The stack is in the semantic state, so roots are enumerable; the allocation lemma takes the set of locals that survive the call |
| CertiGC (Wang, Stark, Appel, arXiv 2609.13186v2, 8 Dec 2026) | A generational copying collector with mutable references, verified in VST | A mutator API "independent of the implementation"; the guarantee is isomorphism of the root-reachable subgraphs (`gc_graph_iso`); roots are read from an explicit stack of frames; client predicates must be invariant under isomorphism. They report finding specifications too weak only when verifying client programs |
| Gammie, Hosking, Engelhardt, PLDI 2015 **[abstract]** | Concurrent real-time collector (Schism) on x86-TSO, Isabelle | A safety proof: reachable objects are not freed |
| CompCert memory model (Leroy, Blazy et al.) **[memory]** | No collector | Blocks and offsets; passes that change allocation are related by *memory injections*. This is the price a refinement pays when two sides allocate differently |
| Iris HeapLang **[memory]** | None: the semantics never deallocates, the logic is affine | A growing heap. Madiot and Pottier (POPL 2022) and Moine et al. (POPL 2023) **[abstract]** show what is needed once a logic *does* reason about reclamation (space credits, reachability, "stackable" stack pointers): much more machinery |
| F* verified GC for OCaml (2025, JAR; OCaml Workshop 2025) **[abstract]** | Stop-the-world mark and sweep integrated with the OCaml runtime | The closest recent "plain mark and sweep for a real language" |
| Melocoton (OOPSLA 2023) **[abstract]** | OCaml/C interface | Rooting foreign-side locals is its own logical problem; one student report says local roots needed an extension |

The common structure:
- The source semantics has **no collector** and a heap that only grows.
- The collector lives **below a representation relation** that is closed under renaming.
- **Roots are data**: an explicit stack or frame list, never "whatever the host language's locals hold".

Verne differs from CakeML in one useful way. Handles are abstract indices and objects are never observably moved, so no renaming is needed if the handle is kept separate from physical placement. That replaces isomorphism by equality **[inferred]**.

### 2.2 What is hard or open

- **Weak references and finalizers make collection observable.** Once a calculus has weak references, adding a GC rule makes evaluation nondeterministic (Hallett and Kfoury 2005 **[abstract]**). A mechanized Lua GC model finds behaviour deterministic under GC without finalizers and weak tables and not with them (Fridlender et al. **[abstract]**). No equality-style refinement survives them without an oracle. I found no 2024-2026 work that removes this difficulty; one search, not exhaustive.
- **Handle reuse versus abstract handles.** A spec with fresh serial handles is simple, but the implementation must then map an unbounded serial space onto bounded memory. A spec that reuses slots must model collection. I found no paper framed this way; it is an engineering trade (§3, R4).

### 2.3 Julia: identity, addresses and what is observable

From Julia's source at v1.14.0-rc1:
- `objectid` of a mutable object is `inthash(address)` (`src/builtins.c:573`), except strings, which hash their bytes (559), and `DataType`, `Module`, `Symbol`, `TypeName`, which have stored or structural hashes (560-591). Immutables hash their contents (`immut_id_`), so an immutable holding a mutable reference depends on that reference's address.
- The default `hash` is `hash(objectid(x), h)` (`base/hashing.jl:46`), seeded with a constant (`hashing.jl:3`). `Dict` places keys by `hash(key) & (sz-1)` (`base/dict.jl:128-135`). The docstring says hashes "may change when a new Julia process is started".
- `Array` is `mutable struct` over `ref::MemoryRef{T}` plus a size (`base/boot.jl:60-85`, comments). Growth is Julia code with a fixed policy (`base/array.jl:1102-1109`).
- `GenericMemory` zero-fills when the element layout asks for it (`src/genericmemory.c:55-98`).

Observed with `julia +1.14.0-rc1`:

| Behaviour | Result |
|---|---|
| `M(1) === M(1)`, `==`, `isequal`, equal hash (mutable `M`) | all `false` |
| `I(1,"s") === I(1,"s")`; same with two distinct mutables inside | `true`; `false` |
| `NaN` fields `===`; `0.0` vs `-0.0` fields | `true`; `false` |
| `Dict(M(i)=>i for i in 1:5)` printed in three processes | **three different orders** |
| `objectid(M(1))` across processes | differs |
| `hash("a")`, `hash((1,2))`, `objectid(:a)` across processes | identical |
| `WeakRef` to a dead object after `GC.gc()` | `.value === nothing` is `true` |
| Mutate a `Vector` key in a `Dict`, then look it up | `false` under old and new contents |
| `finalizer` on a mutable | runs at exit; on an `Int` it is an `ErrorException` |
| `println(Ref{Any}()[])` | `UndefRefError()`; `Memory{Any}(undef,2)` prints `Any[#undef, #undef]` |
| `isassigned(Memory{Int}(undef,2), 1)` | `true` (contents arbitrary **[memory]**) |
| `v = Any[]; push!(v, v); println(v)` | `Any[Any[#= circular reference @-1 =#]]` |
| `const` field write; non-atomic write of `@atomic` field | errors with specific texts |
| `v.ref.mem` before and after growing pushes | a different `Memory` |

So the split is:

| Must be modelled | Free for Verne to choose | Representation only |
|---|---|---|
| Sharing and aliasing of mutables and `Memory` | The value of `objectid`/`hash` of a mutable, and hence orders derived from it | Addresses, object headers, placement |
| `===` (handle equality for mutables, contents otherwise) | Contents of `undef` isbits memory (choose zero) | Inline versus boxed field layout |
| Hashes of immutables, strings and symbols **bit for bit**, since `Dict` order of such keys is stable and printed | When collection happens (if no weak refs or finalizers) | isbits-Union selector bytes |
| `#undef`, `UndefRefError`, `isdefined`, `isassigned`; isbits fields are never `#undef` | | |
| `const` and `@atomic` field errors | | |
| `Memory` identity and length (reachable through `v.ref.mem`, and used by upstream `array.jl`) | | |
| `sizeof` and `isbitstype`, once exposed | | |
| Cycle detection in `show` | | |

### 2.4 Rattle's libraries

Rattle's `rattle/library` has `alloc` (`Vec`, `Box`, `slot`), `arena`, `bump` and `heap`. These are memory allocators. `arena` reclaims only all at once ("Freeing a block does nothing"), `bump` never gives memory back, and `heap` is a malloc replacement with a large proof tree. **None is a traced object store**, and none needs to be: a `Vec<Option<Object>>` with a free list gives per-object reclamation by drop, with no raw pointers **[inferred]**. `ghost` fields exist and are erased (`docs/GUIDE.md` `Even` example; `docs/REFERENCE.md:212`); the documented use is stating invariants. Whether a ghost field can carry a *data* witness (a full list inside a Σ type) is **unverified**, and §4 makes it the first thing to test.

Also relevant: deep recursion already needs a 1 GiB stack, and a larger `Value` or `Exception` variant has overflowed it (`docs/PITFALLS.md:180-188`). Index-based objects avoid recursive drop of long heap chains, and the marker must use a worklist, not recursion.

## 3. Far-out risks, ranked

### R1. Roots are not in the state (bites at M8; decide now)

`run_callee` (`eval/src/eval_ir.rt:602-627`) builds a new `Machine` for the callee, *swaps only the process* into it, and runs. The caller's `Frame` stays in the caller's `m`, held on the Rust stack. The spec does the same: `apply` passes `call_entry body …` to the runner, and that machine contains only the callee's frame (`EvalIr.antt`, `apply`). Evaluated callees and argument vectors (`f`, `vs`) also live in Rust locals (`eval_ir.rt` `user_call` to `apply`).

So a collection triggered inside a call cannot see what the callers hold. #27's "roots: interpreter frames" cannot be implemented against this shape without changing `Machine`, `run_callee`, `apply`, and the proofs that unfold `call_entry` and `returned_from`.

- **Cost now:** one field (a stack of suspended frames) and a push/pop around the call, in one spec function and one code function. The surface is small: calls into method bodies are a few weeks old (#665).
- **Cost late:** the same change after closures, `try`/`catch` (handler frames), iteration protocol and Base code calling back into user methods, each of which adds a new place where values hide in host locals **[inferred]**.
- **Confidence:** high that the roots are absent; medium on how large the late fix is.

### R2. Two evaluators must allocate identically (M8, then closures)

`Agree` demands `Machine.process m ≡ RState.process s` (`Refine.antt:101`). With the heap in `Process` and serial handles, both sides must perform the same allocations in the same order. That holds while allocations come only from builtins that both call through `run_builtin`. It fails the moment lowering introduces an allocation that the resolved tree does not make: `Core.Box` for a captured variable is the obvious one, and temporaries for splatting, comprehensions and destructuring are candidates **[inferred]**. A dead extra object is enough, since the heaps are then unequal.

The fallback is a heap bijection (CompCert's injections, Myreen's `rename`) threaded through 5,078 lines of `Refine.antt`, plus `same_globals`, which compares values that contain handles.

- **Decision to take:** a written rule that *`reval` allocates wherever the IR does*, in the same order. Allocation is part of the meaning of the resolved tree.
- **Cost now:** a sentence in SPEC.md and a property test. **Late:** very high.
- **Confidence:** medium-high.

### R3. Events that hold values are rendered after the heap has changed (M8 and M10)

`uncaught` carries an `Exception`, whose constructors carry `Value`s (`method_error : List ℕ → List Value`, `type_error : Value`, `bounds_error : Value → List Value`; `base/specs/Lib.antt:96-130`). The CLI renders it later with `render_uncaught : Exception → List ℕ` (`cli/specs/Lib.antt:353`). `printed` output is already bytes, so stdout is safe.

Once values are handles, `render_uncaught` needs a heap, and the only one available is the final one. For `julia FILE` the uncaught error ends the program, so the two coincide. In a REPL session (M11, `cli/specs/Session.antt`), or for anything that records an exception and keeps running (a task, a logged `catch`), later mutation would change what the spec says was reported **[inferred]**.

- **Fix:** render at emission. `Event` carries bytes (and an exception type name), never a `Value`. Exceptions *in flight* keep handles, and they are roots.
- **Cost now:** move `render_uncaught` from `cli` into the step that emits the event. It grows with every exception variant added. **Confidence:** high on the structure, medium on when it first shows.

### R4. Handle numbering fixes what the collector can reclaim (M8)

With ghost retention (§4, P1) the spec's handle is a serial number that is never reused. The implementation needs `serial → slot`. A flat `Vec` indexed by serial grows by a few bytes for every allocation ever made, so an allocation-heavy loop leaks without bound despite the collector: 10^9 allocations at 8 bytes is 8 GB **[inferred arithmetic]**. A `u32` handle, as the type store uses, also runs out.

Options: a paged table whose empty pages are dropped; a sorted vector with binary search, compacted at collection; a hash or tree map, if Rattle's proved collections cover it (unverified). The alternative, reusing slot indices in the spec, puts collection into the spec.

- **Decide at M8 design time;** changing handle meaning later touches every heap lemma. Use `u64`. **Confidence:** high that the flat table is wrong; open which structure proves easiest.

### R5. Reads of reclaimed slots leak a precondition everywhere (M8)

A total, never-panicking `read(h)` that must return the spec's object needs a proof that slot `h` is still physically present. If any code may collect at any point, every function holding a `Value` needs "every handle in it is present", which is exactly the leak the question asks about.

The cure is to collect only at **safe points** where all live values are in the machine state: at the head of `run_from`'s statement loop. Between safe points presence only grows, so it is one invariant of the run loop. Inside a statement, functions still need "handles passed in are present", a one-line validity predicate that is preserved by every operation that is not `collect`. A builtin that loops in the host (`sum` over a large array written in Rattle, `repr` of a big structure) cannot collect during the loop; allocating loops therefore belong in Julia (the prelude), not in builtins **[inferred]**.

- **Confidence:** medium. The spike in P1 is meant to measure it.

### R6. A builtin `Vector` now, upstream `array.jl` later (M8 to #101)

#27 starts with `Vector{Any}` and builtin `push!`, `pop!`, indexing. Upstream `Base` defines `Array` in Julia over `Memory`/`MemoryRef` (#103; `base/array.jl`). A native `Vector` object would be a second array implementation to delete, and it cannot answer `v.ref.mem` or reproduce growth. It also hard-codes layout-by-type before M9's parameters exist.

- **Proposal:** the primitive heap objects are **`Memory` (a sequence of possibly unassigned values) and a struct instance (fields)**. `Vector` is a mutable struct holding a memory, a start and a length. Its operations can begin as builtins over those two objects and move to Julia later. isbits packing is then an implementation refinement of `Memory`, invisible to the spec.
- **Cost now:** nothing extra. **Late:** a rewrite of the array specs, builtins and proofs. **Confidence:** high.

### R7. Values stop being self-contained (M8 first mutable struct)

`identical`, `print_value`, `type_of`, `typeof_v` and `call_full` take values only. With handles, printing needs the heap, a visited set for cycles and a new termination measure (`size : Value → ℕ` no longer bounds the walk). `==` on self-containing arrays needs a depth bound that yields `StackOverflowError`. `identical` stays structural if mutables compare by handle: immutables cannot form cycles without a mutable in between.

- **Cost now:** change `call_full`/`print_value` to take a read-only store argument while it is still empty; each new builtin written without it adds to the later edit. **Confidence:** high.

### R8. Fixing what Julia leaves free (M8, then "proofs about Julia programs")

If `objectid` of a mutable is the serial handle, Verne is deterministic where Julia is not. A theorem about a program, such as the order in which a `Dict` with mutable keys iterates, would be true of Verne and false of Julia. Conversely, hashes of immutables, strings and symbols must match Julia exactly, or `Dict`/`Set` printing differs on ordinary programs. That is a large obligation (`base/hashing.jl`) that no issue I searched records.

- **Fix:** the spec takes `ids : ℕ → ℕ` (handle to object id) as a parameter. The implementation picks one; program proofs quantify over all injective choices. Conformance tests must not print orders derived from mutable identity.
- **Cost now:** nothing until `objectid` exists; then one parameter. **Confidence:** high.

### R9. `WeakRef` and finalizers (scope)

#27 excludes finalizers and does not mention `WeakRef`. Both break "collection is invisible". State in SPEC.md that both are `unsupported`, and that if `Base` ever needs them, the spec takes a collection oracle (which handles have been observed dead), so the change is confined to them. #103 counts 13 GC-related foreign symbols, so upstream `Base` will ask. **Confidence:** high.

## 4. Proposal drafts

### P1. The spec heap never collects; reclamation is a representation property

**Problem.** SPEC.md's claim 3 makes collection a change of the model. Every evaluator contract is exact equality with the spec, and lowering relates two semantics by `Process` equality.

**Proposal.**
1. `eval/specs/Heap.antt` (later `crates/heap/specs`): `Heap` is a sequence of objects indexed by serial handle. `alloc` appends, `load` and `store` are lookup and update. There is no `free`. Objects are `memory (List (Option Value))` and `struct type (List (Option Value))`. `Value` gains `ref : ℕ`.
2. `Process` gains `heap`. Nothing else does.
3. The implementation `Store` has model `specs.Heap`. It keeps a ghost copy of the whole sequence and physically holds a subset, with the invariant that each present slot equals the ghost object.
4. `collect(store, roots)` has two contracts: `store.new ≡ store.old` (model unchanged), and `reachable(store.old, roots) ⊆ present(store.new)`.
5. `collect` is called only at the head of `run_from`'s loop (R5).
6. Replace SPEC.md's heap claims by: the model is never changed by collection; everything reachable from the machine's roots stays present; and, as a tested rather than proved property, unreachable objects are reclaimed. State separately that **completeness** (no leak) is a claim of its own, else a collector that does nothing satisfies the rest.

**Alternatives.**
- *Collector in the spec* (CakeML at `wordLang`): needed there because addresses are real; Verne has no reason to expose them in `eval_ir`'s spec.
- *Reachable-part equivalence or renaming* (Myreen, CertiGC): right for a moving collector over shared addresses, but it must be a congruence for the whole evaluator.
- *Reference counting*: cycles (R7's table shows they are ordinary) need a tracing backup anyway.
- *No collector*: acceptable for the first M8 slices, and P1 lets it be added later without touching proofs.

**Cost now.** One spec file, one `Process` field, and the invariant plumbing in `run_from`.

**Saves later.** The collector becomes a crate-local proof. A generational or compacting collector later changes no evaluator theorem.

**First step (one session).** A standalone Rattle crate in a scratch directory: `Store` with `alloc`, `load`, `store`, `collect` over `Option<u64>` pointer objects, a worklist marker, ghost full sequence. It should settle: (a) can a `ghost` field carry a data witness that the `Model` impl projects; (b) does `collect` prove `store.new ≡ store.old` with `never_panics`; (c) how many proof lines the reachability containment takes; (d) what a client of two `alloc`s and a `load` must prove.

**Open questions.** Is completeness of collection a proved claim or a tested one? Is `OutOfMemoryError` an outcome, or does it stay "may abort" (SPEC.md, "What verified means")?

### P2. Roots are part of the state, and the evaluators allocate in step

**Problem.** R1 and R2.

**Proposal.**
1. `Machine` gains `outer : List Frame`. A call pushes the caller's frame; return pops it. `roots(m)` is a spec function: `m.frame`, `m.outer`, `Process.globals`, method bodies' literals, and the value of an exception in flight.
2. Audit rule, written in `eval/README.md`: across any step that can re-enter `run_from`, every live `Value` is in a slot, an SSA value or `outer`. Callee, arguments and iteration state included.
3. SPEC.md rule: `reval` performs every allocation the lowered IR performs, in order. A property test compares whole heaps, not only globals.

**Alternatives.** A registration API for Rust locals (OCaml's `CAMLlocal`, Melocoton shows its logic cost). Conservative scanning of the native stack (not provable in Rattle). Collecting only between top-level statements (simple, but a long-running program is one statement).

**Cost now.** `run_callee`, `apply`, `call_entry`, `returned_from` and their proofs; `reval`'s runner correspondingly.

**Saves later.** M8's collector needs no evaluator restructuring; `try`/`catch`, closures and iteration inherit a place to put live values.

**First step.** Add `outer` to the spec and code of `Machine` alone, prove `eval_ir` again, and count which proof files had to change. That number is the measured version of the "late heap" risk.

**Open question.** Do closures arrive before or after M8? They decide how soon R2's rule is exercised.

### P3. A heap barrier now, before there is a heap

**Problem.** The history shows the state growing field by field (`bodies` arriving around bd629e2, which changed 17 files; `defs` added to the tree `State` in 6ed2dfc), and each widening touches specs, code and lowering proofs: 6ed2dfc changed 4 files including `Front.antt`; 087f6c5, which made builtins see definitions, changed 21 including `Refine.antt` and `Front.antt`. The second kind of change, *builtins needing more of the state*, is exactly what a heap causes for every array operation.

**Proposal.**
1. `run_builtin n vs p` becomes the only builtin entry (it nearly is, since #740). Its pure branch takes a read-only view, `call_full heap n vs`; `print_value` takes it too. With an empty heap these are ignored arguments.
2. `Process` is constructed only in `Process.antt`, through named setters. Proofs use projection lemmas (`globals (set_heap h p) ≡ globals p`), not `record` literals. `Front.antt`, `Eval.antt` and `EvalIr.antt` currently build some records directly.
3. `Event` carries bytes, not values (R3).
4. The tree evaluator stays heap-free: M8 forms are not added to `eval`, and `program-lowers` remains scoped to M4 programs. Its `State` then never changes for the heap.
5. `Value::Str` (#744) stays a value: Julia compares strings by contents, so it never needs identity.

**Alternatives.** A state-monad abstraction over everything (#347's `MS S A` already abstracts `S` for sequencing, which helps the lemmas about `bind` but not the lemmas about particular fields). Waiting for M8.

**Cost now.** A mechanical signature change while there are few builtins that would care.

**Saves later.** M8 adds cases rather than changing signatures.

**First step.** Items 1 and 2 as one PR: add `heap : Unit` to `Process`, thread the view to `call_full`, and record the diff by file. If `Refine.antt` changes by more than signature lines, the barrier is not yet one.

**Open question.** Is retiring the tree evaluator `eval` as a reference spec acceptable once `reval` covers M4? It removes one of the two states entirely.

**Suggested order:** P3, P2, then P1's spike. R6 (`Memory` as the primitive) and R8 (`ids` as a parameter) should be written into #27 when the M8 design is made.

## 5. Sources

**Verne:** `docs/SPEC.md`, `docs/PITFALLS.md`; `eval/specs/{Eval,EvalIr,Process,Monad,Reflect,Builtins}.antt`; `eval/src/{eval_ir,process}.rt`; `base/specs/Lib.antt`; `base/src/values.rt`; `lower/proofs/Refine.antt`; `lower/specs/Reval.antt`; `lower/src/lower_tests.rt`; `cli/specs/{Lib,Session}.antt`; `types/specs/Layout.antt`; issues #27, #101, #103, #344, #741, #744.

**Julia 1.14.0-rc1:** `src/builtins.c`, `src/genericmemory.c`, `base/{boot,array,hashing,dict,runtime_internals,gcutils}.jl`; scripts in [probes/heap/](probes/heap/).

**Rattle:** `rattle/library/{alloc,arena,bump,heap}`, `rattle/docs/{GUIDE,REFERENCE}.md`.

**Literature (text read in part)**
- Myreen, *Reusable verification of a copying collector*, VSTTE 2010. https://www.cl.cam.ac.uk/~mom22/myreen-vstte10.pdf
- Sandberg Ericsson, Myreen, Åman Pohjola, *A verified generational garbage collector for CakeML*, ITP 2017 / JAR 2019. https://research.chalmers.se/publication/510835
- Wang, Stark, Appel, *Verification of a Generational Garbage Collector*, arXiv:2609.13186v2. https://arxiv.org/abs/2609.13186

**Literature (abstract or search summary only)**
- Gammie, Hosking, Engelhardt, *Relaxing safely*, PLDI 2015. https://www.cs.purdue.edu/homes/hosking/papers/pldi15.pdf (download failed)
- Madiot, Pottier, POPL 2022 (PACMPL 6, article 3498672); Moine, Charguéraud, Pottier, POPL 2023. https://popl23.sigplan.org/details/POPL-2023-popl-research-papers/25/A-High-Level-Separation-Logic-for-Heap-Space-under-Garbage-Collection
- Verified OCaml GC in F*, JAR 2025. https://link.springer.com/article/10.1007/s10817-025-09721-0
- Guéneau et al., *Melocoton*, OOPSLA 2023. https://doi.org/10.1145/3622823
- Hallett, Kfoury, *A formal semantics for weak references*, 2005. https://open.bu.edu/items/a8f3c60f-0f41-4a00-b0b7-667cd9ffe40e
- Fridlender et al., *Understanding Lua's garbage collection*. https://arxiv.org/pdf/2005.13057

**Not reopened [memory]:** CompCert memory model and injections (Leroy, Blazy, Appel, Stewart); Iris HeapLang; McCreight et al., PLDI 2007, *A general framework for certifying garbage collectors and their mutators*.

## Not verified

- No build or proof was run. Every claim about what a proof would need is inferred from contracts and specs.
- That a Rattle `ghost` field can hold the full heap (P1 depends on it).
- Which Rattle map structures are proved and suitable for `serial → slot`.
- Whether closures or lowering temporaries will in fact allocate differently in `reval` (R2 is a forecast).
- Julia's collector being non-moving, and `undef` isbits contents being arbitrary, are from memory.
