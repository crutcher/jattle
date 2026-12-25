# Compiler research for an explicit-state Julia

Research note, 2026-12-25. These are proposed experiments, not adopted designs or a
replacement for the issue queue. No build, benchmark or new proof was run for this
note. Existing results below are attributed to their committed reports; theorem
interfaces were inspected where named. All new theorem statements are conjectures.

The strongest compiler opportunity is to make **one small executable semantics
support many independently checked execution strategies**. The first useful
product can be a fast verified oracle for Julia programs. Beating Julia's native
compiler is a separate research question. WasmRef-Isabelle is a relevant precedent:
a refined, verified interpreter became an industrial fuzzing oracle after an older
reference interpreter proved too slow. Its success does not establish Julia's
tractability, but gives a concrete usefulness criterion below native speed.
([WasmRef-Isabelle, PLDI 2023](https://pldi23.sigplan.org/details/pldi-2023-pldi/5/WasmRef-Isabelle-A-Verified-Monadic-Interpreter-and-Industrial-Fuzzing-Oracle-for-We).)

## What the evidence supports

The source keys in the final section pin every local claim. In particular, the
shipping machine, the research definition, and the small proof models are distinct.

| Evidence | What it supports | What it does not establish |
|---|---|---|
| `V` keeps recursive and explicit-stack evaluators with an exact agreement theorem. Its documented fuel is still per activation; depth remains semantic. | Stack representation can change while preserving existing behavior. | A single global work budget, uncaught resource limits, or a wholly stackless front end. |
| `E:Engines.antt` uses a relation between engine and reference states; each engine turn realizes one or more reference moves. `finishes` and `writes-no-more` follow. | A reusable correctness seam for shortcuts and other representations. | Cheap turns, low decoder cost, fast polling, or physical memory sufficiency. |
| `T:definition/src/Meaning.antt` uses `decode`, `shows`, `seen` and `right`. The source explicitly admits an engine whose decoder does the execution. | A sound semantic correspondence. | Evidence that an implementation independently performs the promised work. This is a limitation of the claim, not an inconsistency in the theorem. |
| `T:register/C5–C6` reports 22 Base-function proofs over a small kernel and one Rattle `gcd` replacement. | Per-function proofs and a library replacement can be practical. | A proof about the full research definition, every exception payload, or the executing kernel. |
| `T:register/C9` rejects the general block-engine speed thesis: six reported wins among 30 loops at the larger size, including a rounded threshold case; one win among 12 sealed loops. | Some irregular independent computations remain interesting. | Broad superiority of blocks, or a predictor trained and judged on the same loops. |
| `T:lanes/running/NOTES.md` reports 15–21 lines per extra instruction, but 243 shared loop lines and 472 lines tying it to the model. | Marginal instruction proofs may be cheap. | A verified whole engine. Operand setup, register renaming, tails and other instructions remain outside those claims. |
| `T:kernel/HOTTEST.md` credits 43.7% of steps to the hottest 20 methods, mainly parsing, lowering and display. | Call elimination may matter more than a hand-picked native library. | A measured 1.8× wall-time ceiling: that inference also assumes step share approximates time share. Reprofile before spending a proof budget. |

The sibling `MASTER_PLAN.md` is historical input, not authority. Its “only
architecture”, universal fuel monotonicity, zero-churn, and complete-ITree-benefit
claims do not follow from the cited literature. Its own inspected revision
predates `V`, whose documented fuel and two-root policy differ. Likewise, the old
RFC 10 warning that every engine requires the same internal moves has been partly
overtaken by `E`. The new questions are what its relation may forget and what an
executable engine must additionally demonstrate.

## C1 — Give engines an operational contract as well as a semantic one

**Hypothesis.** Three separate contracts will make optimization proofs both more
honest and easier to reuse: semantic refinement, recoverable state, and bounded
implementation work. Trying to infer all three from `decode` equality conflates
different claims.

Keep the existing refinement theorem. Add a concrete admission package for an
engine: how it initializes from a program; which guest state it represents; how
it emits observations without running a hidden reference interpreter; where it
can return control; and which executable operations its resource counters charge.
For an initial small engine, make reconstruction a program in a restricted
language of field reads, bounded copies, and value conversions. This gives a
checkable way to prohibit executing guest instructions during reconstruction.
Merely documenting that a mathematical `decode` is “structural” proves nothing.

Maintain two counts. A *reference-work* witness describes how many semantic moves
a region replaces. An *implementation-work* count charges allocation, copying,
dispatch and primitive work actually performed. Neither is elapsed time. A
reconstruction cost bound may depend on live state size, but must not depend on
the entire execution history. A transition may do several administrative steps
without guest progress only under a decreasing rank. CompCert's simulation
library provides a precise precedent for well-founded stuttering; it does not
supply Verne's rank or resource model.
([CompCert `Smallstep`](https://compcert.org/doc/html/compcert.common.Smallstep.html).)

**Target.** For admitted states, every completed engine region preserves the
chosen observations and either advances the reference or decreases the
administrative rank. It returns control within its declared implementation-work
bound. Physical allocation is covered separately by C6. A strict replay/debug
profile preserves selected reference stopping points; a sufficient-resources
profile may use different budgets. Neither silently changes a catchable limit.

**First experiment: one session.** Specify admission for two tiny engines: a
register loop with one fused addition and a history-only engine that replays in
`decode`. Both should satisfy semantic refinement; only the first should satisfy
the proposed reconstruction discipline. Add an oversized primitive and a
zero-progress engine as negative cases. No timing result is needed to settle
whether the predicates distinguish these examples.

**Success/kill.** Keep the split if the real engine qualifies with local invariants
and each negative control fails for the intended reason. Reject a design that
counts a replay or unbounded primitive as one cheap operation. Dependencies are
the limit policy and an explicit observation boundary; the immediate risk is an
unmaintainable cost semantics that duplicates the interpreter.

**New relative to the register:** C4 already records the decoder limitation and
the ideas list asks for cost contracts. This proposal supplies a falsifiable
admission experiment and separates physical work from semantic progress.

## C2 — Produce checked native functions by specializing the interpreter

**Hypothesis.** A first Futamura projection can be useful without building a
self-applicable specializer: fix one method's code, residualize its dynamic data,
and emit Rattle plus a certificate. An untrusted generator may explore good
residual programs; only the checker and Rattle toolchain need enter the claim.

Freeze the method body, constants and a declared world assumption. Keep arguments,
mutable cells, external replies and unproved dispatch choices dynamic. The output
must eliminate instruction decoding for the selected region, rather than print
another loop over its instruction list. A branch or recursive call may remain a
branch or call in residual code; specialization must not unroll arbitrary guest
recursion. Unsupported exits transfer through a specified fallback boundary.
This is ordinary partial evaluation applied to a particular interpreter, not a
claim that verification makes partial evaluation automatically effective.
([Jones, Gomard and Sestoft](https://raspi.itu.dk/people/sestoft/pebook/).)

**Target.** Acceptance of `(original region, residual region, certificate)` implies
the C1 semantic contract under the certificate's entry guard. Prove this for
integer arithmetic, branches and one bounded loop first. Include returned values,
errors and state changes. A bounded solver result is useful evidence but is not
an unbounded loop theorem: Alive2 explicitly reports that its bounded validation
can miss bugs. A mechanically proved checker, as in Rideau and Leroy's register
allocation validator, is the stronger model for an accepted result.
([Alive2](https://web.ist.utl.pt/nuno.lopes/pubs/alive2-pldi21.pdf),
[verified register-allocation validation](https://xavierleroy.org/publi/validation-regalloc.pdf).)

**First experiment: two sessions.** Choose one scalar Base method that already
has a proof, one ordinary branch-heavy method selected independently, and one
method that must refuse specialization. Prepare the residual forms and their
entry/exit certificates, then prove the small checker case. In a later measured
pass compare startup, proof time, code size, fallback frequency and execution
against the same reference engine. Include changed inputs and deliberate bad
certificates. Budget generation and checking; a fast residual program is not
worth an hours-long build for a one-shot command.

**Success/kill.** The first payoff is a faster executable oracle or amortized Base
routine, not a win over compiled Julia. Continue if one shared checker accepts a
second function with less proof work than the first. Stop if each function needs
its own interpreter proof, hidden host inference, or full-state conversion at
every instruction. Code size growth above the declared experiment budget also
stops the trial.

**Dependencies and scope.** Requires a runnable verified kernel slice and an
agreed meaning of the input image. Rattle remains read-only. Emit ordinary source
ahead of time; this experiment needs neither executable-memory APIs nor a new
machine-code generator. Native JIT work reopens only after this route demonstrates
a recurring workload and compilation cost that requires runtime specialization.

**New relative to prior notes:** “specialize `step`” and “verne build” are already
parked. The new object is a checked residualization experiment with an independent
second function, an interpreter-elimination check and a compilation-cost ledger.

## C3 — Compile one instruction algebra into execution, footprints and proofs

**Hypothesis.** The primitive-row work can become the common middle language for
reference execution, optimized emission and analysis. Its gain would be a proof
for a constructor that serves many rows, rather than another theorem for every
handwritten primitive or backend.

The research definition already expresses primitives using verbs; Q14 considers
making their programs first-order data. Extend that investigation with **two
interpretations and their connecting theorem**, not just a compact syntax. One
interpretation gives exact sequential behavior. Another emits a scalar Rattle
region. A third computes conservative read/write, allocation and escape summaries
for the optimizer. The summary interpretation is sound by inclusion, not identical
to execution: an unknown call can say “may touch everything”.

The categorical formulation is practical here. Composition must preserve the
meaning of sequence; products describe independent values only where duplication
and discarding are lawful. Reads, writes, throws and requests live in an effectful
interpretation. A Cartesian equation must never duplicate a write or discard a
throwing computation. Elliott's compiler-calculation note demonstrates factoring
a typed functional compiler through algebraic vocabulary, but does not provide
the laws for Julia's mutable, world-sensitive runtime.
([Calculating compilers categorically](https://conal.net/papers/calculating-compilers-categorically/).)

**Target.** For every accepted row, emitted code refines its sequential
interpretation; the analysis contains every location or effect that execution may
touch. This should imply the same invariant for row composition. A validator
checks optimizer proposals against those summaries and the exact semantics; the
analysis is not a source of trusted guesses.

**First experiment: two sessions.** Draw ten rows from the table before extending
the language: scalar conversion, mutable field read, read/write aliasing,
allocation, failure and dynamic lookup must occur. Use the same row data for the
reference meaning, a Rattle-source skeleton and an effect summary. Review the
constructors needed for the two hardest rows, rather than quietly encoding them
as arbitrary host functions. Compare to handwritten contracts of equal strength.

**Success/kill.** Continue if the second interpretation reuses most of the semantic
proof and a new row costs mainly its domain-specific mathematics. Stop if an
“opaque function” escape represents the hard rows, or if the summary always says
everything and authorizes no optimization. The dependency is Q14's primitive
language; this is a joint experiment with the Boot Julia lane. The principal risk
is choosing a language that is a second full Julia interpreter in disguise.

**New relative to Q14:** the acceptance test is cross-interpretation proof reuse
and a useful, conservative summary on randomly selected rows. The proposed
algebra is a means to that measured result, not a reason to replace AnTT's
existing structures.

## C4 — Derive local continuations, then turn known returns into jumps

**Hypothesis.** The next control optimization should eliminate physical frames in
small known-call regions while retaining logical frames at observation points.
This can attack the widespread call overhead in `HOTTEST.md` without proving
twenty unrelated native implementations.

Use continuation-passing style and defunctionalization as a derivation method for
a **small control fragment**: call, return destination, throw, handler entry and
world restoration. Compare the resulting constructors with today's `Suspended`
and `Dest`. Julia's direct assignment-call form matters: returning to `to_place`
can itself throw, in the caller. A recipe that generates only “put into SSA and
continue” is wrong for the actual machine.

Then try local contification: calls whose return continuation is known become
jumps between blocks with explicit arguments. This is narrower than full CPS
conversion and narrower than unrestricted tail-call elimination. Ager et al.
derive machines from evaluators; Flanagan et al.'s retrospective explains why
mixed ANF/SSA/local CPS can express known-continuation jumps that ANF alone does
not expose as naturally. These are methods to instantiate, not theorems about
Verne by analogy.
([functional correspondence](https://www.brics.dk/RS/03/13/BRICS-RS-03-13.pdf),
[compiler derivation](https://www.brics.dk/RS/03/14/BRICS-RS-03-14.pdf),
[ANF/CPS retrospective](https://www.cs.rice.edu/~javaplt/311/Readings/essence-retro.pdf).)

**Target.** A region transformation preserves the machine's trace and exit
behavior under a relation that reconstructs its logical caller chain, world,
handler context and return destination. Selected debug or interruption points
must have a reconstruction map. No claim hides a Julia-visible stack operation
by declaring frames unobservable after the fact.

**First experiment: two sessions.** Derive the continuations for one two-method
call chain and an assignment-call that fails on delivery. Convert the chain into
blocks; add an outer handler as the third case. First use a handwritten derivation
and a commuting diagram. Only after that earns its keep should a generator be
considered. Contrast with simple inline expansion to see whether contification
adds anything.

**Success/kill.** Continue if at least one recurring call pattern loses an actual
frame allocation without losing its required observations, and the bad delivery
case is rejected. Prefer ordinary inlining if it yields the same benefit with
less proof. Stop a whole-language CPS rewrite: `CodeInfo` already exposes much of
the evaluation order, and replacing it would pay a large cost without evidence.
Dependencies are C5 and world/handler contracts. New relative to the parked
derivation idea is the precise optimization and the failing post-return case.

## C5 — Make one checked reconstruction map serve deoptimization, GC and inspection

**Hypothesis.** A single map from optimized live locations to logical machine
state can support engine exits, collector roots and debugger views. Sharing the
map could prevent three independent and inconsistent notions of a suspended
program.

A map identifies code and PC, the caller chain, live slots and SSA values, worlds,
handlers, pending delivery, exceptions and host-request payloads. It can contain
constants and pure rematerialization expressions. It may not repeat an effectful
call to reconstruct a value. The collector view is a root projection of this map;
the debugger view can explicitly mark optimized-away locals. Full old frame
equality is impossible once discarded locals cannot be recovered, so the relation
must state exactly which observations remain supported.

Sourir makes deoptimization assumptions and state translations explicit in IR.
CoreJIT and the later FM-JIT show why optimizing execution, returning to an
interpreter and generating native code are separate proof obligations. They
support making the seam explicit; they do not justify importing an entire JIT
into Verne now.
([Sourir](https://arxiv.org/abs/1711.03050),
[CoreJIT](https://www.o1o.ch/about/assets/courir.pdf),
[FM-JIT](https://arxiv.org/abs/2212.03129).)

**Target.** For every admitted safe point, materialization yields a related
reference state and does not replay an external effect. The roots obtained from
the map include everything required by every permitted continuation, including
exceptional and pending-request paths. Repeated scalar-to-reference fallback
must have cost bounded by the materialized live state, not the whole heap.

**First experiment: two sessions.** Specify maps for four points: before a call,
after a return but before a potentially failing destination write, during a
handler, and while waiting for a reply. Use two representations with genuinely
different slots, not identical state records. Mutate each map by removing one
live value, restoring the wrong world, or duplicating a reply. The checker should
reject them. This directly attacks register F39 and the parked request for an
unlike second engine.

**Success/kill.** Retain one schema if the same certificate supports both resume
correctness and root completeness. Stop if every exit requires replaying the
whole program or copying all allocated objects. Dependencies include the heap
observation relation and C1; the collector's treatment of finalizers and weak
references remains separate. A map cannot make an already-issued write reversible.

## C6 — Prove a useful physical-space bound, beginning with suspended callers

**Hypothesis.** Stacklessness can be made into a predictable memory advantage by
certifying liveness maps and storage bounds, rather than quoting bytes per frame
from one shallow benchmark. `T:register/F28` records 1.3 GB for 50,000 calls with
100 locals: moving the stack to the heap does not solve retention.

Start with a bounded subset whose values have known representation sizes and
whose calls use a flat slot arena. At each safe point retain only values that a
normal, exceptional, or permitted reflective continuation may read. Account for
shared payloads once by heap identity. A bound needs headers, allocated capacity,
alignment, maps, handlers, pending requests, output buffers and temporary space.
Logical depth alone cannot provide it. The live-slot analysis may come from AAM
or another analysis; a small checker validates its certificate.

The initial cost statement can be conservative:

```text
needed_bytes(s) = fixed_runtime
                + frame_headers(s) + retained_slot_storage(s)
                + reachable_payload_storage(s) + temporary_reserve(s)
```

**Target.** Under a specified allocator/collector interface and a representation
invariant, every admitted next step has its required reserve and returns a state
within the capacity bound. For a particular workload, prove the bound is uniform
over the length of execution. CakeML's space-cost work makes the crucial move of
relating an abstract cost semantics to generated code's memory needs; it also
explains why semantic safety alone does not transfer liveness through possible
resource exhaustion.
([CakeML space cost semantics](https://cakeml.org/oopsla20.pdf).)

**First experiment: two sessions.** Compare two hand-audited functions with 100
locals: only two remain live across the recursive call in one, while all remain
live in the other. Derive retained-slot bounds including the return destination.
Add a value used only by a handler; a naive normal-path analysis must fail.
Evaluate space symbolically before any bounded small probe. No deep stress run is
needed for the first result.

**Success/kill.** Continue if the theorem explains the difference and a small
capacity audit covers the actual representation. Report only a slot bound if
payload ownership or allocator overhead remains unknown. Reject any “RSS proved”
claim based on abstract list lengths. A collector-free first experiment may bound
frames while explicitly excluding long-run heap reclamation; it must not claim
an unbounded allocating loop fits forever. This strengthens the register's
live-slot proposal into a path toward a resource theorem.

## C7 — Treat a specialized call as a checked dependency claim

**Hypothesis.** World-age caches can become a proof artifact: a specialization
declares exactly which method and binding facts it relies on, and a checker
validates those facts at entry. This can separate an aggressive optimizer from
the much smaller mechanism that authorizes its shortcut.

A certificate should name the argument-type assumptions, method/body identity,
static parameters, applicable-method facts, world or binding partition, and any
mutable data assumption. An older world can stabilize method visibility without
freezing heap contents. An `invokelatest`-like transition crosses the certificate's
boundary. Unknown applicability cannot be read as false. The proof must include
the negative information needed to exclude a more-specific method, not only a
proof that the selected method accepts the arguments.

Juliette establishes optimization results for its world-age calculus; its paper
deliberately omits loops and mutable variables. It therefore motivates method
dependency certificates but does not establish that arbitrary Julia 1.14 code
never needs mid-frame deoptimization. C5 is still needed for speculative value
assumptions or different runtime representations.
([World Age in Julia, especially §§4.1 and 4.5](https://julbinb.github.io/files/papers/oopsla2020_juliette-world-age.pdf).)

**Target.** A checked certificate implies that the specialized call and ordinary
dispatch enter related bodies under its guard. If a relevant assumption is not
established, the engine falls back before any guest-visible effect. Appending
unrelated definitions preserves a certificate only when its dependency theorem
allows it; a coarse whole-world key is a valid first implementation.

**First experiment: one or two sessions.** Prepare a three-method table and
certificates for one concrete call. Test a new unrelated method, a more-specific
method, a world transition, mutation of a global used by the body, and an
undecided subtype query. First prove the coarse world-key version. Only then ask
whether a smaller dependency set improves reuse enough to justify its checker.

**Success/kill.** Continue if a valid old-world call survives an unrelated
definition while all relevant changes invalidate or preserve it for a stated
reason. Stop the fine-grained version if negative dispatch certificates are more
expensive than the lookup they replace. Dependencies are the actual dispatch
fragment and binding semantics. This is narrower than the old blanket claim
that world age removes deoptimization, and more concrete than “add inline caches”.

## C8 — Reopen lanes only for a declared workload, with fallback proved first

**Hypothesis.** The failed general block-engine experiment leaves two narrower
opportunities: compiled regions that remove interpreter traffic between vector
instructions, and batches of independent executions where shared control can be
amortized. Neither inherits a claim to beat Julia on arbitrary loops.

Choose one workload before tuning: independent scalar searches or recurrences,
or many inputs to one small method. Exclude cross-iteration mutable dependence in
the first round. Preserve the first observable error and the scalar prefix of
effects. A failed speculative batch may restart only if it has made no visible
changes, or if rollback of every relevant change is proved. The current frame
model's “no reachable writes” rule deliberately includes writes before the first
call; `frames/RULE.md` records why a weaker condition was false.

**Target.** The footprint certificate implies noninterference for the chosen
batch, and commit/fallback refines scalar order including failures. Generated
scalar or vector code satisfies the per-instruction semantics and the setup/tail
obligations missing from the six-instruction proof. Float reductions retain their
specified order unless an explicit fidelity class permits another result.

**First experiment: two sessions to prepare; a later bounded run to decide speed.**
Freeze eight new cases with another reader, four likely positives and four
negative controls. Prepare a scalar compiled region and a lane region using the
same input IR. Mutate alias guards, tail lengths and the first failing lane.
Measure the whole execution cost later, including layout conversion, guards,
fallback and transfer if a GPU is involved. Keep the old sealed set as historical
evidence, not the only held-out set after tuning has seen it.

**Success/kill.** A proposed research gate is at least 1.25× end-to-end speed on
three independently selected positive cases with no correctness discrepancy,
while negatives reliably take the scalar path. Report the rejected share as well
as speed. Stop if gains disappear after conversion or if special-casing the
chosen programs explains them. A faster verifier/fuzzer across input batches
also counts as a distinct success, but must be named and measured separately.

**Dependencies and novelty.** C1–C3 and footprint analysis come first. The new
evidence required to reopen C9 is removal of a measured interpreter bottleneck,
or a different declared workload; simply adding more block instructions does not
answer its negative result. GPU execution additionally needs a checked backend
and a numeric contract; the existing PTX prototype is evidence of reach, not of
whole-engine verification.

## Ideas to keep parked, with specific re-entry conditions

| Direction | Disposition now | Evidence needed to reopen |
|---|---|---|
| Whole-language CPS or refocusing rewrite | Derive the C4 control fragment only. The lowered machine already avoids repeated AST decomposition. | A measured source of administrative work that refocusing removes, plus an exact correspondence for return/throw/world behavior. |
| Equality saturation and e-graphs | Do not make a new optimizer platform the next dependency. A small untrusted rewrite search can feed C2's checker first. | Several independently useful, interacting rewrites for which local optimization misses wins; every extracted result checked. Floating-point ring laws, mutation and world changes require explicit side conditions. |
| Broad native JIT | Keep the state/entry seam; use Rattle AOT for the first specialization experiment. | Repeated workloads that justify compilation latency, a supported execution boundary and a plan for code lifetime, GC maps, native faults and runtime effects. FM-JIT is a scale warning as well as a precedent. |
| Software Float64 on WebGPU | A separate numeric research project, not an assumed backend shortcut. The current WGSL scalar list has `f32` and `f16`, not a concrete `f64`. | Verified arithmetic kernels with the required rounding, NaN and subnormal policy, then end-to-end wins including transfer and software arithmetic. ([WGSL scalar types](https://www.w3.org/TR/WGSL/#scalar-types).) |
| ARM or other target execution | Keep source-level engine contracts target-neutral; do not promise an unavailable backend. | A supported Rattle toolchain/runtime path and target-specific validation of layout, operations and host interfaces. Existing Mac timings do not prove Rattle target support. |
| Moving a live parallel run between processors | Keep the reconstruction-map idea, defer a migration product. | A real use case, versioned code/state compatibility, replayable inputs, and a portable representation with a measured transfer bound. |
| Categorical AD, interval or incremental backends | Useful downstream tests of C3's algebra, not evidence that every Julia program fits it. | A precise supported pure/effectful fragment and a second backend whose proof reuses the first interpretation's laws. |

## Order and decision record for the next research turn

Begin with C1's negative controls and C5's unlike representations. They test
whether the common seam is strong enough before another engine is built. Run C2
and C3 on a shared small scalar slice; treat a useful verified oracle as a valid
outcome. C6 can proceed independently on suspended callers. C4 and C7 become
valuable once reconstruction and dispatch facts have a stable home. C8 should
wait for a compiled scalar baseline.

Each experiment should retain its forecast, selected inputs, rejected inputs,
proof boundary, elapsed proof effort and counterexample. Record checking time and
runtime separately. Report a proof of a model as a model proof. No source-level
optimization claim proves Julia's exporter, Rattle's trusted base, the OS host or
the entire binary. Those are explicit links in the chain.

## Reviewed local sources and revision keys

These are source identities, not instructions to move or edit those branches.
Relative paths below are from the named repository root. A path marked “selected”
was read for the named sections; this is not an audit of every file it links.

| Key | Repository and revision |
|---|---|
| `V` | `crutcher/verne`, fetched `origin/main` at `5fe2a481ee298f6979b97a3b6b92508dcd4f9181` |
| `T` | `crutcher/verne`, `rfc02/trunk` at `a4f55d521435ec4a9c645ab980f81168913c354d` |
| `E` | `crutcher/verne`, `rfc02/engine-contract` at `d6d1c245637159cd26127b87cb037efb784cf159` |
| `F` | `crutcher/verne`, `scratch/frontier` at `d6f1552cff747761003292f2ed8141078f80cce7` |
| `N` | sibling `verne-research`, HEAD `d924b2a386c40d1e2adddbd55245b6cd2eefa24e` |
| `P` | sibling `Verne-RFC02` archive, README dated 2026-12-24; its supplied `SHA256SUMS` and this turn's verification are recorded in [sources.md](sources.md) |

**Verne source and reports actually reviewed:**

- `V:docs/design/machine.md` and `V:crates/verne/eval/specs/EvalIr.antt`, selected
  call, destination, fuel and machine definitions. `V` does not yet contain
  `eval/lemmas/Engines.antt` or `Hosts.antt`; they are research-branch evidence.
- `E:crates/verne/eval/lemmas/Engines.antt` and `Hosts.antt`, including the actual
  `Engine`, `finishes`, `jump-right`, `driven` and `goes-on` statements.
- `T:docs/frontier/rfc02/register/{claims,decisions,findings,questions,ideas}.md`;
  engine, cost, memory and performance rows received detailed attention.
- `T:docs/frontier/rfc02/definition/{ARCHITECTURE,SHAPES,DECISIONS,LANES,LOG}.md`,
  selected shape, engine, address, collection and lane sections; and
  `definition/src/Meaning.antt`, especially `Engine`, `reaches`, `in_the_tree`
  and `same_talk`. `Driven.antt` was inspected for the engine/host claims;
  this note does not claim a line-by-line proof audit.
- `T:docs/frontier/rfc02/foundations/README.md` and
  `foundations/src/{Speed,Sim}.antt`, selected model scope and simulation material.
- `T:docs/frontier/rfc02/lanes/results/TABLE.md`, `lanes/frames/RULE.md`,
  `lanes/running/NOTES.md`, and `lanes/gpu/README.md`. Recorded timings were not rerun.
- `T:docs/frontier/rfc02/kernel/HOTTEST.md` and `prove-base/CLAIM.md`.
- `F:docs/frontier/rfcs/02-the-machine.md`, selected original proposal and
  alternatives; `F:docs/frontier/rfcs/10-performance-runway.md`, including its
  performance stages, world-age qualification, AOT alternative and experiments.

**Sibling sources actually reviewed:**

- `N:AGENTS.md` for its evidence standard; no edits were made in that repository.
- `N:rfcs/02-the-machine/stackless-interpreter-analysis.md`, selected feasibility,
  correspondence, frame storage and VM comparison sections.
- `N:rfcs/02-the-machine/MASTER_PLAN.md`, selected claims, re-entry matrix and
  roadmap; the overclaims discussed above are not adopted.
- `N:processed/comparative_vm_survey_computer_science_research_literature.md`,
  selected correspondence and runtime case studies; its numerical and universal
  claims are leads unless independently supported above.
- `N:ideas/VRN-RFC10-{01,02,03}.md` and compiler-related excerpts from
  `N:processed/bunsen_interaction_trees_and_beyond_broader_applications_in_verne.md`.
- `P:README.md`, `research/precedents.md`, `design/03-laws.md`, and selected paper
  metadata in `sources/reading.json`. Its experimental laws are proposed targets,
  not new proofs of the present Verne machine.

All external primary links in this note were checked on 2026-12-25. Paper
abstracts, introductions or the relevant named sections were used; the note does
not claim independent reproduction of their artifacts. No literature priority
claim is made for these combinations.
