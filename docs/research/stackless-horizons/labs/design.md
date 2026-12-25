# X1–X3: design boundaries and completion gates

**Provisional design, 2026-12-25.** See [RFC placement](../PROVISIONAL.md). “Complete” has three
different meanings here: a small checked artifact, the original experiment's exit gate, and a
maintained implementation. The first is within reach of bounded sessions. The latter two require
the bridges below; counting declarations is not a measure of their completion.

## One chain of claims, three independently useful experiments

```mermaid
flowchart LR
  S[Existing Base proof in small kernel] -->|X1 image and execution relation| D[Rich research definition]
  P[Finite primitive descriptions] -->|X2 exact execution reading| D
  P -->|X2 sound effect reading| A[Analysis and proof consumers]
  E[Different engine representation] -->|X3 reconstruction and progress| D
  D -->|Separate maintained implementation bridge| V[Executable Verne]
```

Arrows are proof obligations. Neither the small Base kernel nor the rich definition is identical
to the shipping interpreter. In particular, proving `clamp` against the rich definition would not
prove that the current Verne binary runs it correctly.

| Experiment | Design document | Owned interface | What it must not assume |
|---|---|---|---|
| X1 | [Image and execution bridge](bridge/design.md) | Image certificate, value/frame relation, matching execution and theorem transport | That equal numeric identifiers mean equal methods, or that a relation may assume the execution result it is meant to prove |
| X2 | [Primitive descriptions](primitives/design.md) | Finite syntax, outcome/state execution, conservative effect interpretation and a connecting law | That an opaque host closure or an unchecked row label supplies the hard semantics |
| X3 | [Engine admission](admission/design.md) | Structural reconstruction, guarded request ownership, observable progress and separate work bounds | That a decoder may execute guest code, or that safety alone guarantees progress |

The small labs may share existing lemmas immediately. They should share a new framework only after
a second real case needs the same interface. X1 can establish scalar transport using today's
primitives while X2 explores their representation. X3 can target one existing request constructor
without waiting for a primitive translator or a compiler.

## Interfaces that have to agree

**Identity and observations.** A certificate names source/image revision, method/type mappings,
selected world, supported inputs and observation class. Slot, SSA and program-counter mappings
are explicit. X1 has found that an assignment updates SSA differently in the two machines; a
read-sensitive relation needs checked read coverage, including the successor path. If reflection
or debugging exposes an erased field, either reconstruct it or state that it is outside this
fragment's observation contract. A certificate hash locates data; it is not a semantic proof.

**Outcomes carry the resulting state.** Return, guest throw, unsupported/refused behavior and host
request stay distinct. A failed primitive may already have mutated state; constructing its error
may allocate. X2's effect reading must cover every outcome, and X1/X3 must preserve the observed
outcome and state. Do not replace partial failure with rollback. A host request is data at this
boundary, with an explicit reply/resumption protocol.

**Aliasing and roots.** A logical memory reference can resolve to another backing store. Summaries
must account for that resolution and the relevant world/binding reads. X3's two preserved root
handles do not enumerate Julia's roots, prove transitive tracing, or justify moving collection.
The next real boundary needs a stated relation over its actual caller, task and root fields.

**Progress and resources.** State equality conditional on success is insufficient. A supported
entry needs a finite matching path, and a supported fresh reply must advance it. Invalid input
may leave the state unchanged under the selected protocol. Administrative work, source steps,
model operation counts, elapsed time and allocated bytes remain separate quantities. Inserting
extra statements to repair X1's assignment mismatch needs a PC/step relation and a declared
resource profile; it cannot silently preserve a strict fuel observation.

## Finish the experiments in small, reviewable slices

| Gate | Next concrete deliverable | Evidence required before expanding |
|---|---|---|
| X1.1 | Certificate for actual `clamp` body 196 and its call closure, with the assignment mismatch handled | Validate all referenced reads and identifiers; reject a changed method, used SSA cell or world premise |
| X1.2 | One rich execution path, then all three paths and return into a supported caller | Matching progress and the original result contract, without an interpreter-agreement premise |
| X1.3 | Reuse the bridge for the aliased `reverse!` slice | Shared state/heap relation and locality claim; explicit new lemmas versus reused infrastructure |
| X2.1 | Finite compositional syntax for comparison and one aliasing mutation/error path | Exact reading into existing verbs, sound nontrivial effect reading, and a rejected false summary |
| X2.2 | Account for every row in the frozen twelve-row sample | Each row translated or explicitly rejected; no unchecked closures; partial failure and requests represented |
| X2.3 | A second useful consumer and one newly added row | Reuse of constructor laws, with setup cost separated from per-row work; one justified proof or optimization consequence |
| X3.1 | Real `clock` request/resume adapter with a packed candidate | Use the existing row lemmas; relate task/statement/world/caller state and keep ownership metadata in the adapter |
| X3.2 | Admission over this actual boundary | Initialization, reconstruction, guarded reply, progress and structural-work claims; rejection of replay, stale replies and lost roots |
| X3.3 | One additional boundary or changed layout using the same interface | Expose what was reusable; maintain semantic and resource rejection reasons separately |

X1.3, X2.3 and X3.2 correspond to research exit gates, not a production release. X3.3 is a useful
reuse check before generalizing the contract. A maintained implementation additionally needs
executable refinement, supported-fragment/version policy, routine conformance and regression
checks, artifact generation and invalidation, and integration into the normal crate/build process.
General dispatch, exceptions, GC and compiler passes each bring further obligations.

## Stop rules and next scheduling choice

The approximate remaining effort is summarized below. A session is a focused 2–4-hour block
with the working toolchain and review; these are uncalibrated planning ranges, not delivery
commitments. Shared obligations overlap, so the rows should not be added mechanically.

| Direction | Next convincing result | Larger research result |
|---|---|---|
| X1 | Actual two-statement `convert` body bridge: 1–3 sessions | First scalar `clamp` transport: 7–17 sessions in total; the aliased `reverse!` reuse gate remains additional and unestimated |
| X2 | Typed compositional two-fragment language and generic copy coverage: roughly 4–10 sessions | Frozen twelve-row experiment with a useful second interpretation: roughly 2–4 focused weeks, conditional on a small grammar |
| X3 | Real clock adapter/ownership relation: 1–3 sessions; real packed task transition: another 3–6 | Small executable slice: another 4–10 sessions; a useful call/exception region is further weeks, and general engine admission is open-ended |

Maintained production versions require further engineering and proof work, plausibly months for
the broader programme. No current artifact supports a credible date for “fully built” across
upstream Base, varied primitives and general optimized engines. The detailed notes name what
each range includes; X1's range, for example, does not include its full original two-method gate.

Keep the next two substantive experiments **X1's real image/path bridge and X3's real clock
boundary**. X2's syntax and two readings can stay a small supporting design until the first
nontrivial connecting law exists. The detailed design notes give effort ranges and their assumptions.

Stop or revise X1 if the read-mask certificate cannot justify omitted state, or each function needs
a fresh interpreter simulation. Stop widening X2 if its effect reading becomes uselessly universal
on every mutation row, or difficult semantics escape into closures. Stop widening X3 if useful
reconstruction cannot be expressed structurally, or its progress proof is replaced by assumed
numeric claims. Each is a research result to keep, not a reason to weaken the admission conditions.

No complete direction is yet a low-effort finishing task. Small missing equations can be cheap;
image correspondence, compositional effects and real engine integration are the material work.
Re-estimate after X1.1, X2.1 and X3.1 using changed proof size, new obligations and actual bounded
checker results. Warm-cache elapsed times measure iteration convenience, not remaining engineering
effort or cold validation cost.
