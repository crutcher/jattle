# Replay, analysis, and bounded execution

**Use the stackless machine as an inspectable execution system.** The interesting next step is to
make explanations, schedules, and analysis results answer to the same semantics. A saved stack
alone does not make any of them correct.

All seven directions below are hypotheses. Their starting evidence is inspected source or an
explicitly attributed report. Suggested thresholds are experiment choices, not measured results.
Primary literature was checked on 2026-12-25.

## R1. A replay capsule that is evidence of a run

**What exists.** The walker has both a serialized state and a smaller address that replays from
source. Its log explicitly says an imported state is trusted until the user asks for a replay check.
The register's Q9 remains open: an address, clock, hash order, or other unlogged input can defeat
replay. C19 makes pointer-derived integers a concrete concern, not a hypothetical one.

**New direction.** Define a portable execution capsule whose authoritative contents are the initial
program and image identities, semantic profile, cost-model version and limits, initial world,
admissible input transcript, and observation position. Begin with one task. A later concurrent
capsule must also record thread/task choices and asynchronous-event positions: the definition's
`Meaning.Log` already pairs a thread number with each input. Replaying one recorded schedule does
not quantify over all schedules. A materialized state is only a cache of that meaning. Carry failed requests
and acknowledgments as well as successful replies. Do not reconstruct an interactive host from
the already-emitted output trace: the host may remember failed attempts and private state.

A content identifier detects accidental mismatch; it does not prove that a checkpoint was reached.
Either replay to validate a checkpoint or check a separately justified transition certificate.
Version the transcript's interpretation, including primitive contracts and source-position mapping.
Two engines need agree on guest observations, not serialize the same internal heap.

**Conjectured contract.** Given the same validated capsule and the same admissible host strategy,
two correct engines produce related observable prefixes. Under sufficient resources and supported
operations they reach related guest endings. Identical resource cutoffs require a stricter profile
with shared reference stopping boundaries; equivalent engines with different costs need not stop
at the same point. Distinguish return, escaping exception, refusal, external wait, and resource
cutoff. A prefix ending in silence is not evidence of divergence.

**One-session experiment.** Take the existing aliasing example, one failed write, one read with two
answers, and one address-sensitive program. Replay across two chunk sizes, then alter one image,
reply, world, and cached slot independently. The validator must reject every incompatible change;
an unused checkpoint must be dispensable. Use existing runners or small fixtures, not a new file
format implementation.

**Keep it if** replay validates the whole observable moment with an explicit list of remaining host
assumptions. **Stop expanding it if** the capsule must preserve opaque process addresses or cannot
account for a host interaction. Restrict the supported observation class first.

The rr work demonstrates the practical value of replay and reverse debugging while documenting
environmental constraints. Verne's opportunity is a language-level replay contract, not a claim to
replace rr for native processes.
[O'Callahan et al., 2017](https://arxiv.org/abs/1705.05937).

## R2. Explanations and counterfactual branches checked against execution

**What exists.** `walk` finds the last write to an object's field. Two red teams broke its earlier
line/scope claims; some laws had compared the walker with itself. The corrected tool checks marked
lowering against the actual code. This is strong evidence that source provenance belongs in the
lowering interface, but not a proof that all debugger explanations are sound.

**New direction.** Return an explanation with a small witness: a read of this logical object and
field obtained the value written at this earlier transition, under this world and source mapping.
Add control and dispatch dependencies only when those dependencies can be justified. A dynamic
slice is a set of dependencies on the observed execution; it is not automatically a minimal cause
or a statement about every execution.

The useful counterfactual is a *new run*: restore a validated point, supply a different input or
install a method in a new world, then continue under the corresponding world-age rule. Editing an
active frame's body in place has no defined meaning here. An old frame can retain its old world
while a deliberate latest-world call sees the replacement.

**Conjectured contract.** Checking an explanation witness establishes the claimed read/write
dependency on the validated run. Branching preserves the common prefix and gives a new capsule
from the first changed input or permitted world transition. This is a trace property, not full
causal inference.

**One-session experiment.** Hand-label six small examples: aliases, captured variables when
supported, a failed return store, an exception in cleanup, a late method definition, and an
included file. Compare explanations with independent printed witnesses. Test the counterfactual
on one method replacement and one input replacement.

**Keep it if** every explanation either carries a checkable witness or explicitly declines.
**Reject the approach if** reconstructing names changes code or silent fallback invents a source
location. Coarse truthful positions are acceptable; precise false ones are not.

Whyline provides a precedent for asking about program behavior through relevant runtime events.
Its usability results concern its studied systems, not Verne. The research delta here is a small
semantic checker for the explanation.
[Ko and Myers, CHI 2004](https://www.cs.cmu.edu/~NatProg/papers/Ko2004Whyline.pdf).

## R3. A bounded schedule explorer justified by primitive footprints

**What exists.** `definition/src/Moves.antt:moves` states a commutation result for two distinct
threads running distinct tasks, with nonclashing footprints and neither move ending the run.
`TwoThreads.antt` manually inserts a second thread and checks a particular interleaving. The
register's B3 says an ordinary run starts with one thread and has no operation that starts another.
This is not yet an implementation of Julia threads or a race detector.

Before lifting that example, define and preserve unique ownership of running tasks by threads.
`State.antt` explicitly leaves switching onto an already-running task unchecked. Decide global
termination too: the current step model can set global `over` when one thread finishes. The
two-thread commutation example ends before either thread finishes.

**New direction.** Build a finite schedule explorer over the definition before a parallel runtime.
Use the existing footprint theorem to justify which adjacent schedules may be identified.
Keep a counterexample as a replay capsule. The first payoff is testing the scheduler and a small
lock/channel model; running all of Base's task machinery comes later.

Commuting state updates are not enough for a sound reduction. Independence also needs the
appropriate enabledness preservation; blocking, task creation, exceptions, output, allocation
observations, and termination must be handled. A fixed step bound can itself make two interleavings
look different. The reduction must preserve the chosen bounded observations or explicitly relate
their budgets.

**Conjectured contract.** For a finite, declared transition system and bound, every observable bad
prefix explored by exhaustive scheduling has a representative in the reduced search. First
prove this for two tasks without creation or external input. Do not claim fairness or completeness
for unbounded executions.

**Two-session experiment.** Compare exhaustive and reduced exploration for two private counters,
an aliased counter, a lock-protected update, a blocked receiver, and an exception at a switch point.
First reject duplicate-task switching and check the case where one task finishes while another
still has observable work. Plant a missing write footprint and a wrong enabledness rule. Require identical reachable error
classes and a replayable schedule for each, with a substantial reduction on the independent case.
Follow with one real task primitive only after the model experiment passes.

**Keep it if** the reduction theorem's premises can be checked cheaply on actual moves.
**Stop the thread claim if** the supported subset excludes the synchronization operation the
demonstration needs. Cooperative task behavior is not the set of all native-thread behaviors;
weak-memory atomics require a separate model.

Dynamic partial-order reduction is the relevant precedent: it observes dependencies during
execution to select alternative schedules. The proposed novelty is deriving independence evidence
from the same primitive programs used by the interpreter.
[Flanagan and Godefroid, POPL 2005](https://cormacflanagan.com/papers/popl05.pdf).

FoundationDB is a complementary precedent for controlled fault simulation and reproducible
executions. It motivates modeling the environment deliberately; it does not prove the proposed
schedule reduction or Verne's replay contract.
[Zhou et al., SIGMOD 2021](https://www.foundationdb.org/files/fdb-paper.pdf).

## R4. Derive useful analyses without changing observable inference

**What exists.** The register records a toy type interpretation of the step and symbolic path
generation for Base proofs. It also records that inference affects the result type of some Julia
programs. Replacing Julia's observable inference with any sound overapproximation can therefore
change behavior.

**New direction.** Start with analyses whose outputs are implementation certificates: liveness of
suspended slots, possible effects, initialized registers, candidate callees in a fixed world, or
absence of a write to a selected object. A small checker validates each claimed fact at the point
where an optimizer, collector, or proof uses it. Keep those facts separate from the guest-visible
`return_type` service.

Abstracting Abstract Machines shows how concrete machine refactorings, including store-allocated
continuations and bounded stores, can yield sound analyses. A heap-resident stack alone does not
make Verne a finite-state analyzer. Unbounded values, allocations, code generation, worlds, and
the stack all need an abstraction or a separate pushdown treatment.
[Van Horn and Might, ICFP 2010](https://arxiv.org/abs/1007.4446).

**Conjectured contract.** A concrete transition from a represented state is simulated by an abstract
transition, and a checked abstract fact implies its concrete safety property at a stated world
and code identity. An unknown abstract result cannot become `no method` or a guessed value.

**Two-session experiment.** Derive a liveness/effect analysis for one scalar loop, one recursive
method, and one method mutating an alias. Compare whole-body summaries with path witnesses.
Use one fact to shrink a waiting frame or eliminate a redundant check, with an explicit recovery
map. Test a new method definition and an exceptional exit.

**Keep it if** the first certificate has a real consumer and its checker rejects an incorrect
summary. **Park general inference if** the abstraction immediately collapses to unknown or
the proof requires the full Julia type-search algorithm. Sound but uninformative results are
legitimate failures of this experiment.

## R5. A bounded cooperative runtime from source bytes to final output

**What exists.** At main `5fe2a481`, `cli/verne/src/main.rt` still creates a 1 GiB thread;
`semantics/src/lib.rt` retains `CALL_FRAME_BYTES = 4096` and measured frame assumptions.
The parser and other structural operations still matter even when the machine runs guest calls.
The binary's `Writes` observer uses a trivial ghost observation, so its theorem does not itself
state the OS byte history. ADR 0002 deliberately accepts a thin inspected host.

**New direction.** Treat responsiveness, space fit, and prefix preservation as an end-to-end
research target. Inventory every potentially unbounded phase: parse, lower, type search,
dispatch, copy, destruction, equality, formatting, primitive work, unwind, and callbacks.
Require either bounded work between polls or a resumable state for that phase. A semantic
statement is not a physical time unit.

This need not force every operation into a tiny-step runtime immediately. Measure one troublesome
phase, expose the pause boundary it needs, and prove that suspension preserves its result.
A whole primitive rolled back on cutoff may preserve semantic atomicity while still doing
unbounded pure computation before it reaches the next metered verb.

**Conjectured contract.** Under explicit backend, allocator, and host assumptions, prove that
admitted inputs stay within a stated native-stack bound and each cooperative slice returns within
its declared implementation-work bound. Separately measure latency and stack fit on stated input
families; those measurements do not establish a universal bound. Externally committed output is a
prefix of the specified interaction. Cancellation does not run unspecified guest cleanup.
Acknowledged writes and attempted writes are distinct: an OS error after a partial write needs a
matching host contract.

**Two-session experiment.** First make a static phase table from the code. Then select three
small adversarial families: deep value cleanup, a wide suspended frame, and a long primitive or
parser recovery. For future execution, use `probe.sh`, at most 1 GiB, grow small inputs
geometrically, and extrapolate. Never demonstrate safety by attempting the full native limit.
Include an infinite printer with a failing sink and a prompt followed by a blocking read.

**Keep it if** the table identifies a finite next seam and the seam can be made resumable without
changing guest observations. **Reject a portability claim if** it merely sets
`CALL_FRAME_BYTES = 0`. A wasm/browser host also needs a supported compilation target and a
specified capability surface; current Rattle target constraints remain.

This direction supports an embedded or agent-facing Julia runner. It is not yet a security
isolation theorem: allocator behavior, native host operations, and information outside the
declared observation model remain separate obligations.

## R6. An evidence graph that attacks correlated mistakes

**What exists.** The kernel passed all 204 selected conformance programs, yet later examples
exposed wrong answers. Register F35 records a lowering error copied by its specification.
The older walker laws also passed a wrong implementation. Proof, tests against the same model,
and an independent oracle answer different questions.

**New direction.** Make each proposed user-visible claim point to its semantic statement,
implementation theorem, source-to-code bridge, reference profile, independent fixture family,
and one expected failing mutation. Missing edges are visible coverage gaps. Report proof
coverage by executed path or feature boundary as well as declaration count; keep unsupported,
timeout, disagreement, and pass separate.

This is a research acceptance artifact, not a new project-management framework. The first graph
can be a table for one method. Counts of clauses or tested statements must not be described as
the probability that a program is correct.

**One-session experiment.** For the first bridged Base function, mutate the implementation only,
the spec only, both together, the source map, and the dispatch witness. Name the first independent
check expected to reject each. Include a false premise that removes every interesting execution:
the checker can accept a theorem that says nothing useful.

Metamorphic transformations are valuable when their premises hold. In Julia, a dead assignment
can change scope, a new method can change world age, a renamed undefined variable can change error
text, and an apparently harmless floating expression can change rounding. Use checked IR
transformations or explicit side conditions rather than assuming textual equivalence.
EMI provides a compiler-testing precedent, not a theorem that these Julia rewrites are valid.
[Le, Afshari, and Su, PLDI 2014](https://people.inf.ethz.ch/suz/publications/emi.pdf).

**Keep it if** every correlated mutant is independently exposed or narrows the declared claim.
**Stop adding proof-count metrics if** they can increase while the same observable mistake survives.
The kernel's independent oracle and the proposed fast engine must not quietly share the very helper
being tested.

## R7. World-aware incremental execution with validated read dependencies

**What exists.** The register describes a large speedup from reusing results with known unchanged
reads, but says the cost of recording those reads was not measured. That is a lead, not a usable
performance result. The primitive footprint machinery provides a more defensible starting point.

**New direction.** Reuse a completed region of execution when its read set, code, method visibility,
and relevant host responses are unchanged. For notebook-like use, distinguish rerunning a pure
calculation from replaying an effect that already happened. A cache entry is a transition summary,
with preconditions and a state/output delta, not just an argument/result pair.

Begin with regions that allocate nothing observable and emit no external effects. Mutation,
allocation identity, finalizers, exceptions, and world-sensitive dispatch are separate extensions.
A read footprint collected on one path may justify reusing that path only when all its determining
reads and control conditions are covered.

**Conjectured contract.** A validated cache hit produces a related result and reachable state to
executing the region afresh under the same semantic profile. It preserves any specified resource
behavior, or explicitly uses the sufficient-resources engine contract. Reusing a result cannot
silently skip an observable limit or host interaction.

**Two-session experiment.** Select a small numerical pipeline with a shared mutable input.
Change an unrelated field, then a recorded field, then install an applicable method in a new
world. Each valid reuse must match fresh execution; both relevant changes must invalidate.
Measure dependency recording, validation, memory retention, and warm execution together.

**Keep it if** total repeated-run cost improves on held-out edits and one false dependency is caught.
**Park it if** recording dominates, retained state grows with history, or relevant dependencies
cannot be captured without executing the region again. Persistent heaps are an option only if
this measurement demonstrates a need.

Self-adjusting computation supplies a much closer precedent than ordinary memoization: its semantics
combine change propagation with reuse and prove consistency under a specified mutable-memory
model. That result does not cover Julia's world changes, reflection or arbitrary external effects;
those are the proposed extension's obligations.
[Acar, Blume and Donham, full version of ESOP 2007](https://arxiv.org/abs/1106.0478).

## Further horizons and explicit dispositions

| Direction in the earlier notes | Disposition |
|---|---|
| Exact finite probability and Monte Carlo from one program | Try later as two handlers for an explicit finite-choice effect. A schedule log does not supply probability weights. Keep exact enumeration distinct from statistical estimation. |
| Agent-code capabilities and a virtual OS | R1/R5 provide a route through ADR 0002 proxies. Begin with a mock file/read/write host; unrestricted foreign calls invalidate the closed-world assumptions. |
| Multi-language callbacks | Require the S5 protocol and shared accounting before suspension across a foreign frame. A separate interpreter invocation must not receive a fresh allowance implicitly. |
| Persistent snapshots | Benchmark against existing replay first; the walker already reports cheap backward steps on its tested workloads. |
| Guest-visible continuations and user-defined effects | A language extension, not Julia conformance. Keep under a separate named profile with its own semantics. |
| Deadlock and race reports | Useful exploration outcomes. Do not promise that every Julia program which waits is deadlocked, or that all Base races are unintended. |
| Portability to ARM, wasm, or a browser | Separate semantic portability, backend availability, numeric fidelity, and resource fit. Changing the host wrapper proves none of the other three. |

## Local source review

Unless noted, these are paths in `crutcher/verne` at `rfc02/trunk@a4f55d52`; full revisions and
links are in [sources.md](sources.md).

- `docs/frontier/rfc02/register/{claims,findings,ideas,questions,decisions,main,julia}.md`.
- `docs/frontier/rfc02/walk/{LOG,wished}.md`.
- `docs/frontier/rfc02/definition/LANES.md`.
- `docs/frontier/rfc02/definition/src/{Tasks,Moves,TwoThreads}.antt`: especially `moves`,
  `same_state`, and the manually constructed second thread.
- Main `5fe2a481`: `docs/design/machine.md`, `crates/verne/semantics/src/{lib,profile}.rt`,
  `crates/verne/cli/src/lib.rt`, `crates/verne/cli/verne/src/main.rt`, ADRs 0002, 0007, 0008.
- `Verne-RFC02` packet: `design/03-laws.md`, `plan/experiments.md`, `plan/adoption.md`.
- `napes/verne-research@d924b2a3`: `rfcs/02-the-machine/{README,MASTER_PLAN,stackless-interpreter-analysis}.md`
  (the last for direction coverage), `processed/metamorphic_testing_for_verne.md`, and
  `ideas/VRN-RFC02-01.md` through `VRN-RFC02-21.md` (indexed claims).

No execution, benchmark, or theorem check was performed for these seven hypotheses.
