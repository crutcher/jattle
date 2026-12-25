# A semantic toolkit for the stackless machine

Research proposals, 2026-12-25. No implementation decision is made here. No proof or benchmark was
run for this report. Existing theorem statements and their recorded checks were inspected; new
theorem statements below are research targets.

**The strongest direction is to make one executable machine support several proved readings:**
guest behavior, resource use, interactive protocols, primitive specifications, and eventually
schedule exploration. Keep explicit state as the executable definition. Buy categorical structure
only where it lets the next proof reuse the previous one.

This does not require a tree allocation for each runtime step. It also does not require changing
which machine defines Julia before the bridge between the two candidates is settled.

## What the evidence already says

The original local `main` checkout was older than the fetched baseline. This report distinguishes
three snapshots; the research worktree uses M:

- **M:** `crutcher/verne@5fe2a481ee298f6979b97a3b6b92508dcd4f9181`, fetched `origin/main`.
- **T:** `crutcher/verne@a4f55d521435ec4a9c645ab980f81168913c354d`, `rfc02/trunk`.
- **N:** `napes/verne-research@d924b2a386c40d1e2adddbd55245b6cd2eefa24e`.

`Verne-RFC02` is a supplied, non-Git research packet dated 2026-12-24, with its own `SHA256SUMS`.
Its designs and experiments are proposals, not checked theorems. The older RFC 02 draft on
`scratch/frontier` is useful history; it is not an inventory of today's capabilities.

| Evidence inspected | What follows | What does not follow |
|---|---|---|
| M, `docs/design/machine.md` | Explicit callers, exact agreement with the recursive root, pause/resume laws, and eager output through bindings already exist | One shared run budget, uncaught host limits, input, and tasks are not all delivered by those laws |
| T, `foundations/src/Itree.antt`, `Iter.antt`, `Weak.antt` | AnTT M-types support trees, strong monad laws, iteration, and a weak-equivalence development | The 2026-12-23 claim that AnTT has no coinduction is obsolete; this does not make the shipped evaluator an ITree interpreter |
| T, `Handlers.antt`, `HandlersWeak.antt` | `interp_bind`, `interp_in_bind`, and `interp_in_weak` give real reusable handler laws | They do not say arbitrary state, exception, logging, and scheduler handlers commute |
| T, `Meaning.antt` | Weak equivalence implies equal finite observations; the converse is proved under `IsSet (Shape E R)` | This is not a theorem about arbitrary Julia contexts, heap equivalence, fair schedules, or physical delivery of bytes |
| T, `Sim.antt` | A well-founded index controls unmatched silent progress in a composable simulation | Arbitrarily many silent implementation steps are not licensed without a progress argument |
| T, `readings/Metered.antt` | `answers_right` and `larger_room` quantify over primitive programs built from the verbs | Pure work between verbs, call frames, and other uninstrumented allocations remain unbounded |
| T, register D2 and Q12 | Three direct-state proofs were shorter than their tree versions; the second-effect/second-host comparison is still open | The experiment did not establish that semantic trees never repay their setup cost |

The foundation README explicitly says its results concern a small language, not Verne's evaluators.
Register C1 separately records a theorem about Verne on `rfc02/meaning`, with limits still inside
the tree and no contract on the binary loop. Neither should be rounded up to end-to-end verification.

The sibling `MASTER_PLAN.md` claims its request protocol gives “100% of ITree / Vellvm / DimSum
superpowers.” That is not supported. A replay log for one environment is not equality under every
environment. Chunk invariance is not termination-sensitive weak bisimulation. A request enum is not
an interoperability proof or a sandbox theorem. Explicit frames expose roots, but do not identify
all roots or bound a primitive's native-stack use. The Bunsen comparisons remain engineering
analogies until the relevant simulation, protocol, or noninterference law is proved.

## Category theory that earns its place

These are concrete interfaces to investigate, not a proposal for a general category library.

| Structure | Verne question it answers | Law worth exposing |
|---|---|---|
| Coalgebra: state to one observable layer | Can a total step describe a program that never ends? | Unfolding agrees with one machine move |
| Monad and Kleisli composition | Can one method contract be substituted into a caller? | Return, associativity, congruence under the chosen relation |
| Handler as a morphism | Can a theorem survive changing the host? | Interpretation preserves return, sequencing, and the required form of iteration |
| Relational lifting | Can boxed, flat, and collected states implement one behavior? | Each operation preserves a relation, including aliases and returned handles |
| Ordered resource algebra | Can independently established bounds compose? | Sound sequential composition and monotonicity of sufficient resources |
| Protocol indexing | Can the API rule out a stale reply or invalid callback? | Each transition consumes the right state and produces the next one |

The [ITree paper](https://arxiv.org/abs/1906.00046) supplies a mechanized precedent for effectful,
recursive semantics with reusable equational reasoning. [Plotkin and Pretnar](https://arxiv.org/abs/1312.1399)
explain handlers through free models and homomorphisms. Neither result eliminates the work of
choosing Verne's observations, specifying operations, or connecting the formal model to execution.

## S1. Publish a reusable semantic view of the actual machine

**Bet.** A small, stable observation interface can become the common contract for program proofs,
host bindings, and engine replacement, while the machine remains first-order data.

Keep two views. An **execution view** records charged moves, pause boundaries, host cutoffs, and
pending effects. A **guest view** hides only designated administrative moves and observes returns,
Julia exceptions, requests, and their ordered answers. Unsupported behavior stays a named refusal.
Return values use an explicit value relation when heaps differ; they are not silently compared by
physical handle number.

The new work is an adequacy bridge for a real interactive slice. The toy tree library already
exists. Reimplementing its monad laws would add little. Start at a fixed method body with a
selected world and related store. Move to a whole-file theorem only after top-level stages and
lowering are represented.

**Target.** For every permitted reply strategy, every finite observation produced by the
implementation is admitted by the guest view. Add the converse under sufficient resources and
supported operations. Establish termination-sensitive agreement on the deterministic supported
fragment, not merely “if the implementation returns, its result is right.” An always-refusing
engine must fail the usefulness contract.

Use trees equipped with an equivalence relation as the first API. T's `Quotient.antt` descends
`bind` when the continuation returns an actual tree, and proves a representative choice for Boolean
results. It does not construct general `bind` for continuations returning the quotient. Its
representative-picking construction would need more choice in the general case; that is not a
universal impossibility theorem for every quotient construction. Keeping representatives with
proved congruence avoids making this question a prerequisite.

**Two-session experiment.** Compare a direct-state proof with the semantic view for a nested call
that writes a prompt, reads a Boolean or EOF, mutates a cell, and either returns or throws. Then
add a second host and one response constructor. Count changed proof statements, handwritten proof
lines, checker time, and any new trusted assumptions. Require a symbolic theorem over the replies.
Test silent divergence, output followed by divergence, normal return, and refusal separately.

Use T's actual definition as the first target, with any missing read adapter stated as an initial
obligation. M's process events currently contain only writes, uncaught exceptions and logs, and its
machine throws are terminal. Bridging M begins with its existing write/escaping-exception slice;
input and live handlers are separate extensions. A newly invented toy IO interpreter does not
count as the actual-machine bridge.

**Success:** the second proof reuses a generic law and changes fewer client obligations. **Kill or
narrow:** observations omit an error/delivery case, a new axiom is needed, or the adapter duplicates
the evaluator. Depend on the existing plain-data step and a typed input protocol; do not wait for
full Base bootstrapping. This directly addresses register Q12 and develops D2 rather than reversing it.

## S2. Make handler composition a checked operation

**Bet.** The next substantial proof saving comes from verifying how effects combine, not from
representing more operations as events.

A useful first library has only three readings: scripted input/output, state mutation, and Julia
exception handling. Keep Verne's hard cutoff separate. State how a write before a throw persists,
how a failed host write is classified, and when exception rendering executes. The machine can keep
deterministic heap and dispatch operations internal; semantic handlers need not all be runtime
requests.

A handler preserving `bind` is not permission to swap it with another handler. For example, rolling
back state on failure and retaining state on failure are different specifications. Likewise, moving
logging across an exception handler can lose a prefix or duplicate output. Reordering is justified
by an explicit interchange law for the relevant operations, or by a smaller invariant that proves
the two readings agree on this fragment.

**Target.** Given handlers `H` and `K`, prove either a fusion equation for their composition, or a
conditional commutation equation under noninterference. Include state and returned-value relations
in the statement. Extend the existing `interp_in_bind` theorem to the iteration shape actually used
by a method or session; inspect exact versus weak equality before choosing the statement.

**Two-session experiment.** First prove a single end-to-end method property under a scripted host.
Replace the host with a buffered host, and add EOF or a scoped read effect. In the direct-state
control, make the same changes. A third run swaps state and exception handling deliberately: a
mutation before throw must expose the difference. Require at least two programs using the same
handler law. Record separate costs for library setup and client proofs.

Use S1's declared T baseline. A buffered host needs flush-before-read or blocking, a defined
acknowledgment point, and a partial/failed-write contract preserving the committed prefix. Otherwise
a buffered prompt can prevent the next input from arriving. Without that protocol, claim only
noninteractive final-output equivalence. R5 separates attempted from acknowledged output.

**Success:** the second program's proof survives the new host unchanged, or changes only its
boundary premise. **Kill:** the proof inspects every event's continuation again, or the law's
premises merely restate the whole-program conclusion. The payoff is a verified binding toolkit for
CLI, REPL, tests, and later foreign services. [Vellvm's artifact](https://zenodo.org/records/4777196)
is a concrete precedent for layered IR semantics and a refining interpreter, not evidence that
Verne already has that refinement. LLVM's treatment of undefined behavior must not be imported into
Julia error semantics.

## S3. Turn primitive programs into a common source of execution and proof obligations

**Bet.** The finite `Do` language can support a small verification-condition generator and sound
abstract readings, making a primitive's semantics useful to more than its concrete interpreter.

T's `Verbs.antt` already describes primitive work using eight operations, plus normal return,
Julia throw, and refusal. `perform`, footprints, collection-aware execution, and metering reuse
this description. This is stronger evidence than an analogy to free monads: generic theorems
already quantify over the primitive programs. The missing extension is a specification reading
that clients can use without opening every implementation path.

Start with a weakest-precondition reading for one primitive, with separate postconditions for all
three endings. For deterministic state, a soundness statement has the form: if `wp p Q s`, then
executing `p` from `s` establishes `Q` of its outcome and final state. A second interpretation can
produce a conservative effect summary or an abstract result set. That reading needs a sound
concretization relation; mapping Julia types to a convenient lattice does not establish one.

The [Dijkstra Monads for All](https://arxiv.org/abs/1903.01237) result explains how a morphism from
computations to specifications yields a program-logic interface. This is a design guide here, not
a requirement to port F* or its automation. Verne can first prove the few concrete interpretation
laws it needs by structural induction over `Do`.

**Target.** Establish return and sequencing laws once, then a soundness theorem per operation.
Require the primitive library to export those laws. A derived effect summary must overapproximate
state changes, method-table reads, and exceptional exits; it cannot classify a call as pure merely
because its present execution wrote nothing.

**Two-session experiment.** Draw 10–12 primitive rows before implementing the reading. Include
memory access, allocation, a type query, a definition update, and an error. Prove two method-local
properties using the new reading and compare with current path enumeration. Keep one deliberately
false postcondition and one omitted side effect as rejection witnesses. If function-valued
continuations prevent analysis, record exactly which operation needs the proposed first-order
primitive IR from Q14; do not redesign every row preemptively.

**Success:** one generic law eliminates repeated proof structure in at least three varied rows and
detects both mutants. **Kill or narrow:** a useful summary requires unrestricted semantic execution,
or a “no exception” abstraction hides refusal. This is a credible bridge from Boot Julia's primitive
table to proofs of Base and checked optimization hints. It does not certify the imported image,
dispatch search, or the compiled kernel.

## S4. Give resource facts their own compositional meaning

**Bet.** Treating costs as a separate interpretation can preserve exact debugging while allowing
an optimized engine to take a different number of steps.

There are at least three different claims: exact reference cost, a sufficient bound for completion,
and actual native memory fit. They cannot share one unqualified “fuel” theorem. T's
`Limits.same_report` already permits a different budget for weakly equivalent trees; it does not
promise equality at the same budget. M retains the recursive evaluator's per-activation fuel and
depth-as-Julia-error policy. The research variant's uncatchable host limits are an open semantic
decision, D4, not a fact to smuggle into a proof.

Begin with small cost records, not a general graded-monad framework. Counts add. Peaks require the
residual balance: if `(d,p)` records net allocation and peak extra allocation for a finite segment,
then the candidate sequential composition is `(d1+d2, max(p1,d1+p2))`, with a signed balance and
validity premises for deallocation. This is a proposed accounting model, not yet a GC theorem.
Live-memory bounds also require an object-size model and roots. Worst-case time needs bounds on
pure work between verbs and host calls.

**Target.** Prove that erasing cost annotations preserves guest meaning; composing two certified
segments composes their sufficient budgets; and a strict engine mode reproduces reference cutoff
boundaries. A separate fast mode may carry a sufficient-resource theorem. Neither permits it to
skip an observable Julia error or arbitrarily delay an external request.

**Two-session experiment.** Use a call with a large temporary allocation, an early throw, and a
second call after the first frees its temporary state. Compare naive additive peaks with a
balance-and-peak summary. Include a pure computation between verbs to demonstrate exactly what
the model misses. Then use one fused instruction to show why cost erasure must be explicit.

**Success:** the summary composes without reopening either body and predicts a real boundary in a
small instrumented model. **Kill:** the summary underestimates a suspended frame or needs a hidden
assumption that GC always runs at the best moment. Reopen graded costs only if the concrete algebra
has two consumers. [Katsumata's work on effect grading](https://www.kurims.kyoto-u.ac.jp/~sinya/research.html)
provides the categorical motivation for ordered sequential effects; the engineering objective is a
usable bound, not a library of abstractions.

## S5. Prove a continuation boundary that remains valid under an unknown host

**Bet.** A protocol-indexed boundary can make a Verne computation a safely reusable component:
paused, served by different hosts, or called from another language without resetting its logical
context.

The existing request/reply idea is necessary but incomplete. `Waiting<Request>` identifies the
reply type. An owned continuation enforces one use inside Rattle. A serialized or remote protocol
also needs an identity and generation check, since a copied message bypasses in-process ownership.
Cancellation, guest exceptions, host failure, and host resource cutoff require distinct transitions.
None automatically grants exactly-once external IO after a crash.

**Target.** For every host satisfying a stated protocol, composing the host with the component
preserves its contract. A protocol specifies which requests may occur, what replies mean, who owns
live values while suspended, and the effect of cancellation. A callback must carry the same
resource account, caller context, world visibility, and roots, or be explicitly refused. The
environment's postconditions are premises; a type-correct arbitrary reply is not necessarily a
semantically valid reply.

**Two-session experiment.** Use a simulated foreign operation that calls one Julia method and
returns its answer. Keep cross-foreign suspension forbidden initially. Show that a callback cannot
obtain fresh fuel, lose a pending exception, or return into another request. Test wrong reply kind,
stale reply, duplicate reply, a throwing callback, and cancellation. Establish one substitution
theorem between two host implementations of that service. No native library is needed.

**Success:** replacing the service leaves the component proof intact and all stale/duplicate cases
are rejected before guest mutation. **Kill or narrow:** the ABI requires a second untracked native
continuation or assumptions about the host that cannot be stated at the boundary.

[DimSum](https://plv.mpi-sws.org/dimsum/) is relevant because it proves modular interaction across
languages with different memory and control models, including coroutine and pointer-comparison
examples. It is a substantial verification framework, realized using Iris. A request protocol is a
possible input to such a proof, not a substitute for it. Session-type ideas can inform the protocol;
they do not by themselves prove Julia task deadlock freedom or compatibility with arbitrary C.

## S6. Separate reproducible schedules from all-schedule meaning

**Bet.** Keep execution deterministic with a schedule supplied as data, then build a distinct
semantic reading that quantifies over admissible schedules. This gives a clean escalation path
from replay to race exploration without immediately changing the runtime representation.

A single schedule answers what happened. A set of schedules answers what may happen. A fairness
condition answers which infinite executions count. These are separate contracts. Hiding a yield as
an ordinary silent step can invalidate contextual equivalence when another task observes the
difference. Likewise, sequentially consistent interleavings are not the whole semantics of weak
hardware memory.

T already proves conditions under which disjoint primitive work commutes, and has two-thread
examples on the definition. That suggests a derived schedule-reduction theorem. It does not yet
establish that every relevant Julia schedule is represented, or that reductions preserve liveness.
First establish injective thread-to-running-task ownership and specify global termination.
T currently lacks the guard against switching onto an already-running task; the example deliberately
stops before either thread finishes. Distinct-task hypotheses are obligations, not automatic facts.

**Target.** First show that adjacent independent moves can be exchanged without changing a chosen
finite observation and without invalidating the remaining schedule. Lift that to a reduced set of
schedules under an explicit dependence relation. For liveness, specify a fairness predicate and
show the reduction preserves it; otherwise advertise only bounded safety exploration.

**Two-session experiment.** A two-task model shares one cell and a synchronization operation.
Enumerate a tiny bounded schedule set and compare its observations with reduction using the
existing footprint laws. Include dependence hidden through an alias, definition-table mutation,
and an output operation. Add a starvation execution to show why finite safety agreement does not
prove fair termination. Mandatory negative cases are duplicate-task switching and one task
finishing while another still has observable work.

**Success:** the reduced search preserves every bounded bad observation and shrinks a genuinely
independent case. **Kill:** independence is inferred only from the chosen run when another order
changes the accesses, or a scheduling-visible yield is erased.

Reopen CTrees only when an internal-choice equation or a universal scheduling property is awkward
in this indexed model. [Choice Trees](https://arxiv.org/abs/2211.06863) distinguishes nondeterministic
branching from external events and supplies concurrency case studies. The later
[concurrent-memory work](https://cambium.inria.fr/~yzakowsk/papers/micro-threads.pdf) demonstrates
separate thread and memory interpretation stages, but its stated weak-memory limitations matter.
Neither makes a full Julia memory model a small follow-up. Guarded trees are a different issue;
ordinary task scheduling alone is not their justification.

## S7. Test modular proofs about closures before choosing a higher-order logic

**Bet.** A method contract should survive being called as a closure under another caller, heap,
handler, and legal world. That is the real pressure test for a reusable Julia program logic.

Julia closures can be represented first-order as code identity plus captured values. That gives
the current machine a useful starting point. But a local contract that equates whole states is
too strong, and one that ignores reachable captured state is too weak. A returned closure may
observe later mutation, invoke newly selected methods under specified world rules, or throw into
its caller. A theorem over one completed integer result does not establish this behavior.

**Target.** Define an abstract module state and a relation to its concrete reachable heap. The
closure contract quantifies over allowed future calls, relates effects and normal/exceptional
outcomes, and preserves the module invariant. Keep the world parameter explicit. Frame only state
that the callee cannot reach or affect. Start with a first-order simulation and induction over a
finite client interaction sequence.

**Two-session experiment.** A closure captures a mutable counter and calls a supplied callback.
Two independent clients call it under different outer frames; one callback throws after mutating
state. Reuse the closure theorem without unfolding its body. Introduce a second concrete layout
for the captured cell and check whether the same client theorem transports. Report which missing
rule blocks a recursive closure or callback reentry.

**Success:** both clients use the same local contract, with exceptions and aliases included.
**Kill or narrow:** the invariant assumes clients never access a value they can actually receive,
or the proof works only for one fixed call sequence. This reopens relational program logic on a
demonstrated need; it does not demand a separation-logic rewrite.

[Guarded Interaction Trees](https://arxiv.org/abs/2307.08514) offers a formal treatment of
higher-order computations and effects, with a separation logic and adequacy results in Iris over
guarded type theory. That is a serious alternative if the first-order representation cannot support
the desired abstraction. Porting its metatheory to AnTT is a research project of its own. Keep it
parked until this experiment identifies a concrete higher-order obligation the simpler model
cannot express or reuse economically.

### A narrower representation experiment: univalence

The register also parks proof transport by cubical paths and heap equality by univalence. There is
a precise local precedent worth keeping: T's `Buffer.antt` does **not** equate a raw buffer with a
list. Several buffers can differ above their live top. It quotients buffers by their `view`, proves
`stack_is_list` under an `IsSet` premise, and obtains `stack_path` using `iso_to_path`. The
`push_view` and `pop_view` operation squares still have to be proved before operations descend.

The worthwhile experiment is to transport one pure client law between a list stack and that
quotiented buffer, then compare the proof and checker cost with an ordinary representation
relation. Keep the concrete buffer as runtime state. A pass requires that the transported law
actually serves a caller proof and the construction fits the target's universe constraints without
new axioms. Stop if transport hides more obligations than it removes.

This is a different tool from engine simulation. Changing step count, permitting refusal,
collecting unreachable objects, or exposing addresses need not give an equivalence of raw state
types. For those changes use an observation relation and progress theorem. Univalence can
transport facts once an appropriate equivalence has been established; it does not establish that
GC, an address policy, or a different execution engine is semantically invisible. Keep this as a
small optional experiment under S7, not a prerequisite for the machine bridge.

## What to try first

| Direction | Immediate value | First dependency | Decision after the small experiment |
|---|---|---|---|
| S1 semantic view | One contract shared across consumers | Real typed input slice | Keep only if a second consumer reuses it |
| S2 handler composition | Fewer repeated host/session proofs | S1 or existing toy handlers | Promote a few laws, not an event taxonomy |
| S3 primitive proof reading | Reusable Base obligations | Stable verb meanings | Expand to a randomly selected row sample |
| S4 resource reading | Honest cost and memory claims | Concrete accounting model | Grade only the costs actually modeled |
| S5 open-component protocol | Safe resumption and callback context | Request ownership and world contract | Keep unsupported transitions explicit |
| S6 schedule meaning | Foundations for bounded race exploration | Defined task transitions | Choose indexed schedules before CTrees |
| S7 closure abstraction | User-program proof reuse | Heap/world relations | Choose stronger logic only from a failure |

S2 and S3 are the best early research bets. S1 supplies their common boundary. S4 and S5 constrain
future interfaces before they become hard to change. S6 and S7 deserve small models, with broad
framework work contingent on those models exposing a real gap.

## Source review ledger

The entries below identify files actually read or theorem declarations inspected. Recorded build
claims were not rerun. They allow a later session to distinguish this report's evidence from the
much larger set of documents merely indexed by those sources.

| Source | Files and sections reviewed |
|---|---|
| M, `crutcher/verne` | `docs/design/machine.md`; interpreter claim in `docs/SPEC.md` |
| T, under `docs/frontier/rfc02/` | `README.md`; `register/claims.md`, `decisions.md`, `questions.md`; semantic/control/proof/resource/task rows in `register/ideas.md` |
| T foundations | `foundations/README.md`; definitions and theorem declarations in `src/Itree.antt`, `Iter.antt`, `Weak.antt`; `src/Meaning.antt`, `Quotient.antt`, `Handlers.antt`, `Buffer.antt`, `Layout.antt`; `interp_in_weak` in `HandlersWeak.antt`; `Sys`, `Answer`, `Sim` and progress witnesses in `Sim.antt`; `output_grows` and `same_report` in `Limits.antt` |
| T primitive interpretations | `readings/README.md`, `Metered.antt`; `definition/src/Verbs.antt` through the verb interpretation and address model; declarations and scope comments of `Commute.antt`, `Moves.antt`, `TwoThreads.antt`, `Driven.antt` |
| Supplied `Verne-RFC02` packet | `README.md`; `design/04-itrees.md`; limits/observation portions of `design/03-laws.md`; experiments E1–E10 in `plan/experiments.md` |
| N sibling research | `AGENTS.md`; `processed/interaction_trees_and_stackless_interpreter_architecture_for_verne.md`; `processed/bunsen_interaction_trees_and_beyond_broader_applications_in_verne.md`; `reviews/bunsen-rosetta-stone-and-cross-rfc-applications.md`; first architectural sections of `rfcs/02-the-machine/MASTER_PLAN.md`; ideas `VRN-RFC02-11`, `14`, `16`, `19`, `20`; theorem plan headings in `processed/formal_verification_antt_proof_strategy_for_stackless_verne.md` |

External primary sources linked at the claims they support were checked on 2026-12-25. The paper
abstracts, project pages, and cited technical sections support the comparisons; no external
artifact was built. Literature results motivate the proposed experiments. They are not evidence
that Verne's concrete engine has passed them.
