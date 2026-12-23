# RFC 03: A heap that never collects in the spec, behind state interfaces

> **Verdict: pending review.** Brief: [../reviews/03-heap-and-state-interfaces.md](../reviews/03-heap-and-state-interfaces.md).

*Scratch draft, 2026-12-23, against `main` at `7f00e9a`. Not a decision. Paths without a prefix are under
`crates/verne/`; line numbers are at `7f00e9a`. Research behind it, in `docs/frontier/research/`: heap
(all), proofeng (R2, R4, P1), perf (R1, R3, P2), programs (R4–R5).*

## Context

Verne is Julia 1.14's core, written in Rattle (a verified language) with specs and proofs in AnTT. Every
`eval_ir` function's contract says its result and its new `Machine` are *equal* to a spec function's
(`m.new ≡ spec…`). All evaluator state that outlives a statement lives in one record, `Process`
(`eval/specs/Process.antt`): globals, definitions with the type store, and the output trace. `eval_ir`
(IR), `reval` (resolved trees, `lower/specs/Reval.antt`), the CLI and the lowering proofs all share it.
Today every Julia value is an immutable tree, copied on read; there is no heap.

Milestones involved (`docs/SPEC.md:244-256`): **M8** heap and arrays (the collector, `Vector`, `String`,
`Symbol`, `Char`), then everything after it, since each later feature adds state. The parts touched:
SPEC.md's heap claims (`docs/SPEC.md:198-205`), `Process`, `Value`, the builtins' signatures, and the
relations `Agree` and `Matches` in the lowering proofs.

## Problem

Four decisions are best made before M8's first layer, and each gets more expensive with every proof
written against the current shape.

1. **SPEC.md's third heap claim makes collection a change of the model.** "A collection leaves the model
   unchanged on everything reachable from the roots" (`docs/SPEC.md:205`) means the model after a
   collection differs on unreachable objects. Every `eval_ir` contract is an exact equality, and lowering
   relates the two semantics by `Process` equality (`Agree`). Under claim 3, each of those turns into
   "agrees on the reachable part", a relation that must be a congruence for the whole evaluator and carried
   through 5,078 lines of `Refine.antt`.
2. **The state has grown field by field, and each widening rippled** through the proofs. A heap makes
   every array builtin need more of the state.
3. **There are almost no abstraction barriers.** Nearly every spec definition is `abbrev pub`, so proofs
   unfold records directly, and a new field touches every place one is built.
4. **Contracts already observe internals a faster engine won't reproduce.** `spec.apply` interns a call
   tuple type and returns the grown type store. A dispatch cache hit that skips interning is then *not
   equal* to the spec, though no Julia program can tell.

## Evidence

- **SPEC.md's heap claims.** `docs/SPEC.md:198-205`: the store is "a finite map from handles to objects";
  "every handle that is reachable from the roots names a live object whose layout matches its type";
  "reads and writes act on the model as map lookup and update"; "a collection leaves the model unchanged
  on everything reachable from the roots". *Rechecked.*
- **Contracts are equalities.** For example `call` (`eval/src/eval_ir.rt:313-315`):
  `ensures { m.new ≡ (spec.call_with … m.old).1 }`. *Rechecked.*
- **Lowering relates processes by equality.** `Agree` (`lower/proofs/Refine.antt:100-103`) begins
  `Machine.process m ≡ rv.RState.process s`. `Refine.antt` is 5,078 lines. *Rechecked.*
- **Widenings rippled.** Adding `bodies` (bd629e2) changed 17 files; one shared `run_builtin` (087f6c5)
  changed 21, including `Refine.antt` and `Front.antt` (`git show --stat`). *Rechecked; the draft's 13 and
  17 are corrected here.* seL4's experience: a cross-cutting feature cost 17–32% of the original proof
  effort, in proportion to the invariants it added, not its code size. *From the proofeng report.*
- **No barriers.** In `crates/verne/*/specs/*.antt`, 1,758 definitions are `abbrev pub`, 77
  `unfoldable pub`, and 6 plain `pub`, though AnTT shuts definitions by default. `find` (`:82`),
  `assign` (`:116`), `define_const` (`:122`), `set_defs` (`:127`), `set_globals` (`:130`) and `emit`
  (`:133`) in `eval/specs/Process.antt` are all `abbrev`. *Rechecked.*
- **Opacity has failed here before.** `docs/PITFALLS.md:89-91`: making `keeps` `unfoldable` "left 249
  goals", because the tactic didn't discharge the rules' side conditions. *Rechecked.*
- **Contracts observe interning.** `apply` (`eval/specs/EvalIr.antt:207-216`) computes
  `call_type (pr.Defs.store defs) fv vs` and puts the grown store into the machine
  (`with_process (pr.set_defs (d.with_store ty.0 defs) p) m`) before dispatching. *Rechecked.*
- **Builtins' callers.** `call_full` has 5 call sites outside its definition (`git grep call_full`).
  *Rechecked.*
- **The type store is append-only, and its lemmas use that** (`types/lemmas/Stable.antt`). *Rechecked
  (file).* A mutable, collected heap isn't prefix-monotone.
- **Julia has cycles.** On 1.14.0-rc1, `v = Any[]; push!(v, v); println(v)` prints
  `Any[Any[#= circular reference @-1 =#]]`. *Rechecked.*
- **Values are copied on read.** Reading an 800-element tuple from a slot costs about 11 ns per element
  on the `verne` binary. *From the perf report, measured on a loaded machine.*
- **`objectid` is an address hash.** Julia's `objectid` of a mutable is `inthash(address)`, and differs
  between processes, so `Dict` order with mutable keys does too. *From the heap report.*

## Proposal

Four decisions, then smaller rules.

1. **The spec heap only grows.** Collection is a property of the representation, invisible to every
   evaluator theorem: `collect` keeps `store.new ≡ store.old` (the model) and keeps everything reachable
   physically present. Replace SPEC.md's third heap claim with this.
2. **The heap lives in `Process`.** Its primitive objects are **`Memory`** (a sequence of possibly
   unassigned values) and **struct instances**. `Array` is a mutable struct over a `Memory`, as upstream
   Julia builds it.
3. **State is reached through interfaces with laws,** not by unfolding records. Data a later milestone
   will re-represent (bindings, the trace, definitions, frames, and the heap from its first line) becomes
   `unfoldable pub` behind CompCert-style get/set laws. Step functions stay transparent.
4. **Two observation levels.** Inside the semantics stack (`reval` ⇄ `eval_ir`), processes stay *equal*:
   `reval` allocates exactly where the IR allocates, in order. Below the spec (caches, compiled paths, any
   backend), the obligation is `agrees`: the same trace and ending, with globals and definitions equal up
   to an embedding of store handles.

### The heap (`eval/specs/Heap.antt`, later `crates/heap`)

- `Heap` is a sequence of objects indexed by **serial handle** (`u64`), never reused. `alloc` appends;
  `load` and `store` look up and update. There is no `free`.
- Objects: `memory (List (Option Value))` and `instance type (List (Option Value))`. `Value` gains
  `ref ℕ`. `===` is handle equality for mutables and stays structural for immutables. Immutables can't
  form cycles without a mutable between them.
- The implementation's `Store` has model `specs.Heap`, keeps a **ghost** copy of the whole sequence,
  physically holds a subset, and maps serial to slot through a structure whose empty parts are dropped. A
  flat `Vec` indexed by serial would leak about 8 bytes for every allocation ever made.
- `collect(store, roots)` ensures `store.new ≡ store.old` and `reachable(store.old, roots) ⊆
  present(store.new)`. Roots are a spec function of the machine (RFC 02). Collection happens only at the
  head of `run`'s loop, so "every handle in a live value is present" is one loop invariant.
- **Completeness** (unreachable objects are reclaimed) is a separate, tested claim. Otherwise a collector
  that does nothing meets the contract.
- `WeakRef` and finalizers stay unsupported. They make collection observable (Hallett and Kfoury;
  Fridlender et al. on Lua). If upstream Base ever needs them, the spec takes a collection oracle, and
  only those operations change.

### Interfaces

- **A rule for AGENTS.md:** data a later milestone re-represents is `unfoldable pub` with a laws module
  (get-after-set same and other, untouched components preserved, the trace only grows). `abbrev` is for
  functions whose clauses *are* the specification.
- **The heap is a record of operations with law fields** (`alloc`, `load`, `store`, `reachable`,
  `collect`), with the list model as its instance. Evaluator proofs use the laws, never the model.
- **`Matches` and `Agree` become records with named fields** and per-operation preservation lemmas. A new
  component then adds a field and a few lemmas, not an edit at every construction (#804 item 4).
- **Builtins take a read-only heap view now,** while the heap is empty: `call_full heap n vs`, and
  `print_value` likewise.
- **`Process` is built only in `Process.antt`,** through named setters. `Front.antt`, `Eval.antt` and
  `EvalIr.antt` currently build some records by hand.

### Observation levels

- **A rule for SPEC.md:** `reval` performs every allocation the lowered IR performs, in order. The first
  things that could break it are a `Core.Box` for a captured variable (closures) and lowering temporaries
  for splatting or destructuring. A property test compares whole heaps, not only globals.
- **`agrees p q`** for anything below the spec (#352's cache, #353's backends): equal traces and endings,
  with globals and definitions equal up to a store embedding. Alternatively, for dispatch alone: dispatch
  on a list of argument types, so that a call allocates nothing.

### Smaller rules

- **`Value`'s code representation is hidden behind its model.** Strings (#744), tuples, instances and
  names get shared payloads, so a slot read doesn't deep-copy.
- **`objectid` of a mutable is a spec parameter** (`ids : ℕ → ℕ`, injective), not the serial handle. A
  program theorem must not depend on it, and conformance must not print it. Hashes of immutables, strings
  and symbols must match Julia bit for bit (RFC 08, RFC 09).
- **Keep the type store and the heap separate.** The type store's lemmas rest on append-only growth; a
  collected heap isn't prefix-monotone.

## Alternatives

- **The collector in the spec** (CakeML's `wordLang`). Needed there because addresses are real. Verne's
  handles are abstract, so equality can replace CakeML's isomorphism.
- **Reachable-part equivalence or renaming** (Myreen, VSTTE 2010; CertiGC, Wang, Stark and Appel, arXiv
  2609.13186). Right for a moving collector over shared addresses, but it must be a congruence for the
  whole evaluator.
- **Reference counting.** Cycles are ordinary in Julia (see Evidence), so a tracing backup is needed
  anyway.
- **Everything opaque.** `docs/PITFALLS.md:89-91` records the `keeps` case, where opacity left 249 goals.
  Opacity is cheap only where interface lemmas fire easily, which is why step functions stay transparent.
- **Full CertiKOS layering with contextual refinement.** Far more machinery than one interpreter needs.

## Experiment

Three spikes, one session each:

1. **The barrier, measured.** Make `find`, `assign`, `define_const` and `set_globals` `unfoldable`, add
   the laws the errors ask for, and rebuild `eval` and `lower`. Record the failing goals, the lines needed
   to fix them, and step counts before and after. Then add a dummy field to `Process` on both branches and
   compare the changed lines. **Supports:** the dummy field's diff drops sharply behind the barrier, and the
   fix-up is under a few hundred lines. **Refutes:** the tactic can't use the laws (then file a minimal
   `upstream-rattle` case), or the fix-up is larger than the ripple it prevents.
2. **The ghost heap.** A standalone crate in a scratch directory: a `Store` with `alloc`, `load`, `store`
   and `collect` over `Option<u64>` pointer objects, a worklist marker and a ghost full sequence. It
   settles whether a Rattle `ghost` field can carry a *data* witness that the `Model` impl projects
   (unverified; decision 1 depends on it), whether `collect` proves `store.new ≡ store.old` under
   `never_panics`, and what a client of two `alloc`s and a `load` must prove. **Refutes decision 1** if
   Rattle can't project a ghost witness into the model.
3. **The observation question.** Change only `spec.apply` to drop the interned call tuple from the
   resulting store, and count the proofs that break. That is the price of "contracts observe internals"
   today.

## Decide by

**Before M8's first layer.** Now it is one spec file (`Heap.antt`), a `Process` field, and laws modules
for the components that will change. Later, the collector enters every evaluator theorem through claim 3,
and each new field ripples at the size the proofs have grown to by then (the research forecasts about 5×
today's, which nobody measured).

## Open questions

- Is completeness of collection a proved claim or a tested one? Is `OutOfMemoryError` an outcome, or does
  it stay "may abort"?
- Can the tree evaluator stay heap-free, scoped to M4, so its `State` never changes? (RFC 04)
- Is a shut spec acceptable for review, given that reviewers read definitions either way? Should the
  interface rule in AGENTS.md override the Rattle skill's "write `abbrev pub`"?
- Do closures arrive before or after M8? They decide how soon the allocate-in-step rule is tested.

## Related proposals

- **RFC 02, the machine:** frames as data in the spec, which is what makes roots a spec function and
  safe points the head of one loop.
- **RFC 04, reference semantics and coverage:** names `eval_ir` with the heap as *the* semantics, and
  keeps the tree evaluator a heap-free M4 theorem.
- **RFC 08, fidelity charter:** which outputs must match Julia exactly, and which up to a normalisation
  (addresses, `objectid`-driven order).
- **RFC 09, foreign surface and text:** hashes of strings and symbols that decide printed `Dict` order.
- **RFC 10, performance runway:** caches and backends below the spec, held to `agrees`.

## Would become

Amendments to SPEC.md's heap claims and to #27 (`Memory` as the primitive, roots, safe points, `ids` as a
parameter); a T2 issue for the interface rule and its laws modules; and the `agrees` relation folded into
#353.
