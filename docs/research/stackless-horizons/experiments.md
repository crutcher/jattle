# Seven experiments before the next large implementation

These are the original proposed research trials. The [bounded follow-up](labs/README.md) now
records a partial X1 primitive bridge, an X3 reconstruction/protocol model, and X2 source fragments.
Their full exit gates below remain open. A “session” is a scope boundary for the first question,
not a promise that its mechanization will finish in that time. Preserve a failed conjecture and
its smallest counterexample as a useful result.

The later [design pass](labs/design.md) gives concrete interfaces, remaining effort ranges,
completion gates and [provisional RFC placement](PROVISIONAL.md).

The recommendation is to start **X1 and X3**: test whether the proof islands connect, and whether
the engine contract permits genuinely different implementations without becoming vacuous. X2 is
the largest multiplier if those seams work. X4 is the fair test of the ITree investment. X5–X7
give the programme independent practical payoffs.

## The portfolio

| Trial | First question | Smallest durable result | Larger research payoff |
|---|---|---|---|
| X1: transport a Base contract | Can a theorem survive the move from the small proof kernel to the definition? | One shared relation and a transferred scalar theorem, or a precise blocking operation | A verified kernel executing the upstream library that its proofs describe |
| X2: interpret primitive programs several ways | Do execution, footprints and proof obligations share enough structure? | A varied frozen row sample and two connected interpretations | A small semantic middle language for engines, analyses and library proofs |
| X3: admit an unlike engine | Can the contract allow changed layouts while rejecting hidden replay and nonprogress? | Two representations, one reconstruction map and negative controls | Checked optimization, collection and debugging on a common boundary |
| X4: pay for a second host | Does a tree view reduce the marginal cost of interaction proofs? | The same method property under two host protocols | Reusable semantics for CLI, REPL, replay and foreign callbacks |
| X5: carry a proof across a Base update | What can be checked without reproving the algorithm? | A version-specific certificate with one accepted and one rejected change | Proof-carrying library updates and compatibility reports |
| X6: validate a replay explanation | Is a reported state or dependency actually justified by the run? | A replay capsule and a checked dependency witness | A semantic laboratory for debugging and bounded schedule exploration |
| X7: account for the work between polls | Where can a semantic step still monopolize time or native stack? | A complete phase inventory and one bounded resumable seam | Predictable interruption and memory behavior through the full execution path |

Run at most two implementation trials at once, with at most four vCPUs in total. Reserve one
reader for statements and negative cases before scaling a proof. Keep Rattle read-only. Any later
limit probe uses `tools/shell/probe.sh`, starts small, stays below its 1 GiB cap, and extrapolates.
No trial needs a deep stress run to establish its first result.

## X1. Bridge a library proof before proving more library functions

**Input.** Pin one rc1 image and the actual `clamp` and `reverse!` bodies already used by the
small proof kernel. Record primitive versions, frozen world, return relation and alias assumptions.
Use B1's two stages: small kernel to definition, then definition to executable implementation.
Do not silently treat the unproved Rattle kernel as the second stage.

**First pass.** Draw the simulation obligations, including image linking, primitive agreement and
finite matching progress. Attempt `clamp` first. The second case is `reverse!` on a slice sharing
its `Memory` with another vector. Defer arbitrary `unsafe_wrap` aliases and live caller handlers.
Once the returning slice works, identify the additional obligations for a throwing method and
its actual exception payload; a theorem for terminal throws does not establish catch/finally.

**Negative cases.** Mismatched method identity; a changed primitive contract; altered world;
aliasing outside the stated fragment; an implementation that always refuses or stutters forever.

**Output.** A relation diagram, exact assumptions, one transferred contract, a small lemma reuse
ledger, and the first unsupported constructor. Keep code identities beside proof identities.

**Decision.** Expand only if the second method reuses the bridge rather than duplicating the
interpreter proof. If the bridge fails, stop counting further isolated functions as progress on
end-to-end verification and investigate the named obstruction. The existing function proofs
remain useful at their stated boundary. See [B1](boot-and-library-semantics.md).

## X2. Make one primitive description serve several consumers

**Input.** Freeze twelve rows before changing the syntax, stratified across scalar conversion,
field access, aliasing reads/writes, allocation and allocation failure, throw, refusal, lookup,
definition update, a host request and a loop. Categories may overlap. B3 proposes twelve;
C3's ten-row minimum is covered by this shared sample. Include the awkward rows, not only those
that fit the first grammar. These are rows of the primitive table, not a claim to cover all Julia
builtins or every Base helper.

**First pass.** Describe the rows in a typed first-order program language based on the existing
verbs. Give it exact execution and one additional useful interpretation: conservative footprints
or weakest preconditions. State the connecting theorem constructor by constructor. Use the same
data to sketch residual Rattle for one scalar row; compiling all rows is a later obligation.
Conditional, exceptional and refused outcomes must all have explicit meanings.

**Negative cases.** A hidden host function used for the hard row; a missing alias write; a throw
discarded by a Cartesian rewrite; a metering charge that omits large pure computation; an abstract
summary precise only on the example input. An unknown footprint may conservatively be large, but
the sample must contain at least one useful, justified optimization or proof consequence.

**Output.** The frozen sample, grammar, two interpretations, their claimed relation, proof-size
accounting and the rejected rows. Keep mathematical per-row lemmas separate from framework cost.

**Decision.** Continue when a second consumer and a new row reuse the same constructor laws.
Stop widening the language if the hard semantics escape into unchecked closures or it simply
becomes a second Julia interpreter. See [B3](boot-and-library-semantics.md),
[S3](semantics-and-effects.md) and [C3](compilers-and-engines.md).

## X3. A heap relation and an engine admission test

**Input.** Use two intentionally unlike representations: logical references in the definition and
a compact slot/handle representation. Fix which Julia observations are supported, including later
use of a returned alias. A heap renaming must not change an exposed numeric address accidentally.
Start with a fragment excluding unsupported finalizers, weak references and arbitrary pointer
arithmetic; record the cost of those exclusions. B4's existing collector theorem conditionally
preserves answers and refuses `locate`; it is not a progress theorem for every memory program.

**First pass.** State three contracts separately: semantic refinement, reconstruction, and bounded
implementation work. Reconstruct one caller chain at four points: before a call, before a failing
return-store, inside a handler, and awaiting a reply. Relate worlds, handler state, live values and
request ownership. If the selected baseline cannot express one point, make that a declared model
extension rather than pretending the main evaluator supports it.

**Negative cases.** A history-only engine whose decoder reruns the reference; an always-refusing
engine; an uncharged expensive primitive; a dropped exception-only root; wrong-world restoration;
a reply applied twice; returned aliases with different future behavior; a pointer-derived integer
mistakenly treated as an opaque handle. The first two can satisfy weak correctness statements and
must fail the proposed usefulness/admission conditions.

**Output.** A representation relation, a restricted reconstruction program, costs charged, and a
matrix showing which contract rejects each negative case. The immediate target is a clear small
statement and counterexample suite, not a new whole-engine implementation.

**Decision.** Continue if the unlike representation qualifies without whole-history replay and
the same reconstruction map can justify both resume and root completeness. Otherwise narrow the
observation class or the representation before adding a faster engine. See
[B4–B5](boot-and-library-semantics.md) and [C1/C5/C6](compilers-and-engines.md).

## X4. The second-host test for ITrees

**Input.** Use the research definition T as the initial target. Main M currently supports writes,
uncaught exceptions and logs, with terminal machine throws; bridging it starts with that slice.
Any typed-read adapter needed for T is a prerequisite. An invented miniature IO interpreter is
only a preliminary model, not the actual-machine result.

**First pass.** A nested call prints a prompt, obtains Boolean/EOF input, mutates a cell and returns
or throws. State the property symbolically over replies. Compare direct request/resume reasoning
with the existing AnTT tree view. Then change the host and add a response constructor. Require a
second client to use the same law. For buffering, specify flush-before-read, acknowledgment,
partial writes and failure prefixes before claiming interactive equivalence.

**Negative cases.** Silent divergence confused with termination; a write lost before a throw;
state rollback introduced by swapping handlers; an unflushed prompt; refusal hidden as divergence;
a failed write followed by guest work the actual host would never perform.

**Output.** Separate setup and marginal proof costs, changed client statements, assumptions,
checker time, and the concrete handler law reused. Runtime allocation of trees is not required.

**Decision.** Retain the semantic view if the second host/client reduces repeated proof work.
Retain plain data as the definition unless a separate experiment justifies changing it. A negative
result should identify the law or adapter cost that failed to amortize. This addresses Q12 without
repeating the earlier three tiny direct-versus-tree examples. See [S1–S2](semantics-and-effects.md).

## X5. A proof-carrying Base update

**Input.** Pin two Julia versions and the full dependencies of one already-proved method. Begin
with renamed temporary identifiers under an observation class that permits those names to differ.
A block split is only a later candidate: it must preserve charged behavior in a strict profile,
or carry an explicit step relation under sufficient-resource equivalence. State how source/PC
observations correspond rather than assuming every administrative change is invisible.
The register's 92.7% normalized-body stability is encouraging corpus evidence, not a theorem that
normalization preserves meaning or that a same-looking body has the same primitive environment.

**First pass.** Have an untrusted producer propose a correspondence certificate. Check the
normalization and region correspondence, code/image identity, world/binding assumptions and
primitive contracts. Transport the method theorem through the accepted relation. A later trial
can accept a genuine algorithmic change through a new local lemma.

**Negative cases.** One changed literal; altered overflow/error behavior; a different selected
method in a new world; a change hidden by overaggressive normalization; a same body with a changed
primitive; an inference result that becomes guest-visible. Validate allowed changes and reject
the rest with a named reason.

**Output.** An accepted certificate, a rejected certificate, the transported statement, and a
compatibility report divided into unchanged dependencies, checked equivalence and unresolved
differences. Never label unknown cases equivalent or treat a bounded solver result as an unbounded
loop theorem.

**Decision.** Expand if a second method uses the same checker. Stop if each release requires
rerunning the whole mathematical proof under the name “transport,” or if the certificate's trusted
normalizer is effectively a compiler. See [B8/B6/B7](boot-and-library-semantics.md) and
[C2/C7](compilers-and-engines.md).

## X6. A semantic laboratory with honest replay

**Input.** Use the existing walker, one-task runs, a pinned image and a versioned transcript. A
checkpoint is a cache until replay or a transition certificate validates it. Include failed
requests and acknowledgments. Keep exact cutoff replay under a strict versioned cost profile;
different optimized engines instead need prefix agreement and sufficient-resource completion.

**First pass.** Check an explanation of the last write seen by an aliased read. Branch at one
changed input or permitted new-world method installation, producing a new run. Mutate the cached
state, code identity, reply and source mapping separately. The capsule should survive deletion of
its cached state and reject incompatible substitutions.

**Second, conditional pass.** Add recorded scheduling choices, then bounded exploration. Before
applying footprint commutation, prove unique ownership of running tasks by threads and state what
happens when one task ends. Compare exhaustive and reduced schedules on a declared finite system.

**Negative cases.** Two threads owning one task; one task terminating while another still has
output; a missing write footprint; blocked-task enabledness changing; address-derived data
missing from replay; a source line invented by reconstruction. Distinguish a valid dependency
witness from a minimal causal explanation.

**Output.** A replayable counterexample, the witness checker interface, a host/scheduler assumption
list, and exhaustive-versus-reduced bounded observations. This is useful before any claim about
all Julia threads or fair infinite execution.

**Decision.** Continue if discrepancies become small independently reproducible witnesses. Stop
promising portability if raw process addresses or unlogged inputs are indispensable. Restrict the
supported replay class and document it. See [R1–R3](replay-analysis-and-runtime.md) and
[S6](semantics-and-effects.md).

## X7. An end-to-end budget, starting with one seam

**Input.** Inventory parsing, lowering, subtype/dispatch search, copying, destruction, equality,
formatting, primitive work, exception unwinding and callbacks. Use main's actual CLI and both
roots: the 1 GiB thread and frame-size constants remain evidence of unresolved native-stack
dependencies. A semantic move is not a unit of wall time or allocated bytes.

**First pass.** Pick one troublesome phase. Define a resumable state and a concrete work counter,
then state that each slice reaches a poll within a bound and suspension preserves the supported
observations. Separately audit native-stack use and storage reserve. Begin with hand-audited
small cases; latency measurements belong to a later bounded run and cannot prove a universal bound.

**Negative cases.** A giant pure computation between metered verbs; recursive drop of a deep value;
100 locals retained across a call though only two remain live; a root used only by a handler;
failed or partial output; a callback resetting the resource account; a “stackless” loop whose
parser or formatter still consumes unbounded native stack.

**Output.** A phase table, the chosen seam and unsupported phases, work/space obligations, and a
future measurement protocol. Keep reference moves, implementation work, logical live slots,
allocated capacity, measured RSS and wall time in distinct columns.

**Decision.** Expand only after the chosen seam has both a meaningful bound and an executable
accounting path. Do not claim browser/Wasm support from setting a frame constant to zero: target,
host and capability support are separate dependencies. See [R5](replay-analysis-and-runtime.md),
[S4–S5](semantics-and-effects.md) and [C6](compilers-and-engines.md).

## Longer horizons and what would unlock them

| Ambition | Why it is worth preserving | Evidence required before making it a project |
|---|---|---|
| A mostly self-hosted Julia semantic image | Replace opaque initialization loans with replayable initialization and a checked seed | B2 reconstructs a meaningful Base island without silently retaining the old environment |
| Verified specialization as a practical Julia oracle | A reference engine can become useful for fuzzing and verification well before it beats native Julia | C2 removes decoding, accepts a second function through one checker, and measures compilation plus execution cost |
| Checked cross-version library releases | Treat compatibility as proof transport over explicit dependencies | X1 and X5 work on independently selected methods, including mutation or exceptions |
| Reusable open-component semantics | Prove Julia clients against hosts, callbacks and eventually other languages | X4 and S5 preserve ownership, worlds, errors and resource accounts; a real second component benefits |
| Schedule and counterfactual exploration | Turn inspectable continuations into a research debugger with checked explanations | X6 establishes valid scheduling, replay completeness and bounded reduction before broad concurrency claims |
| Incremental or batched execution | Reuse exact semantic dependencies across changed inputs or many runs | R7 accounts for recording/validation overhead; C8 beats a compiled scalar baseline on fresh cases |
| Higher-order categorical proof infrastructure | Reuse laws for closures, representations and analyses | A concrete S7 proof fails for a reason guarded trees or a stronger logic actually fixes; framework size is measured |

These are connections worth testing, not literature-priority claims. No broad rewrite, JIT,
unrestricted e-graph optimizer, guest continuation API or GPU backend is a prerequisite for the
first seven trials.

## Evidence to retain from every trial

Record the exact statement before implementation, source revisions, selected and rejected inputs,
independent oracle, resource and observation profile, changed assumptions, proof/checking effort,
runtime evidence when any, negative controls, and the final keep/narrow/stop decision. Store
counterexamples beside successful cases. A proof checker accepting a statement is evidence of
that statement; a second reader must still determine whether it is the statement the product needs.

The four inherited laws remain useful review questions: temporal composition across pauses,
contextual substitution under callers/handlers/worlds, resource monotonicity under its declared
policy, and observational agreement. [Coverage](coverage.md) maps them and the earlier E1–E10
experiments to this portfolio. No issue was claimed or architectural choice ratified by this packet.
