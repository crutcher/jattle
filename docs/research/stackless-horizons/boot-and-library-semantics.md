# Boot Julia: make the library executable evidence

Research proposal, 2026-12-25. This document proposes experiments, not changes to
Verne's accepted semantics. No builds, proofs or benchmarks were run for this
review. Results below are attributed to their recorded experiments; theorem
statements were read where indicated. Source snapshots and reading scope appear
at the end.

**The strongest direction is a small kernel that can execute the very library
code its proofs describe.** Verne already has the three important pieces, but
their connection is incomplete: a semantic definition, an executable kernel,
and a small proof kernel with theorems about upstream `Base`. Connecting those
pieces is more valuable than accumulating another isolated collection of proved
functions.

Boot Julia should remain two separate hypotheses. Running upstream `Base` over
Verne's own front end is the current research choice, register D1. Running
Julia's parser and lowerer as interpreted programs is a larger, retained
alternative. Neither implies that Julia's C runtime is small in semantic
complexity. The control loop can be small while memory, dispatch, initialization,
reflection and foreign operations remain large obligations.

## What the present evidence establishes

Use these as separate baselines. Combining their pass counts would conceal their
different dependencies.

| Artifact | Recorded result | Boundary that remains |
|---|---|---|
| `frontier/boot-julia` toy, `09a862ec` | Host-Julia toy runs `Base` as data: 203 of 204 conformance programs agree; interpreting its front end too gives 202 agreements and one step cutoff | Host values, memory, dispatch, generated-function execution and some inference are loans. The toy demonstrates control structure, not an independent Julia implementation |
| `rfc02/trunk` executable `kernel`, C7 | 204 of 204 conformance programs print as rc1 | About 28,000 lines of unproved Rattle. The image contains 2.3 million objects and 78,153 inference answers. Known wrong answers outside that corpus remain |
| `rfc02/trunk` semantic `definition` | Explicit state, primitives over eight state verbs, generic engine and reordering results | Runs in the proof checker. B1 says no proved executable interpreter of this definition yet connects program theorems to a runnable product |
| `prove-base`, C5–C6 | Twenty-two function claims over rc1-lowered code; a Rattle `gcd` refines the small kernel's execution of Base | Its `Kernel.antt` and `Heap.antt` are separate from the definition. Exception claims cover types, not payloads; aliased memories made by `unsafe_wrap` are excluded |
| Own front end plus upstream Base, C18 | Of 1,008 documentation examples: 380 agree, 541 refuse, 44 differ, 43 stop in the kernel | These are user examples lowered by Verne, with Base still lowered by Julia. They do not show that Verne can lower Base correctly |

The kernel ledger is unusually useful evidence. It lists static image loans,
stubs, unsupported operations and unchecked behavior separately. For example,
`GC.gc()` is a no-op only under a restricted policy; weak references and
finalizers make collection observable. The inference table affects speed, but
cannot automatically be called a disposable cache: recorded bugs showed that
the compiler's cached effects and image state could be observed.

The following eight directions turn those boundaries into research questions.
Their gates are proposed in advance, not measured outcomes.

## B1. Transport one Base theorem across all three machines

**Hypothesis.** A theorem about upstream code can survive changes of machine
representation without being reproved as arithmetic or data-structure reasoning.
The missing deliverable is a reusable simulation between the proof kernel and
the definition, followed by a separately proved executable interpreter.

The existing `Local.Of.under` theorem is a useful starting point. It lifts a
terminating run under additional caller frames for any image and primitive
table. Its state has terminal `raised` outcomes; it does not establish
composition with a caller's live `catch` or `finally`. `MemStatements.antt`
states `Reverse_any` and `Search_any` for vectors occupying part of a memory,
including preservation of the memory outside that part. This is stronger than
testing a few arrays, but narrower than arbitrary Julia memory aliases.

**New work.** Define an image-link relation and a value/state relation between
the small kernel and the definition. The relation must explain method identity,
static parameters, worlds, memory references and outcome kinds. A shared method
name or identical printed result is insufficient. Initially restrict it to a
frozen world and normally returning methods; record those restrictions in the
theorem rather than treating them as engineering details.

The conjectured result is: if a linked method satisfies a contract in the small
kernel, the definition begins in a related state, its image and primitive
operations are supported, and sufficient resources are supplied, its corresponding
run returns a related value and preserves the stated heap footprint. Termination
transfer additionally requires finite matching progress: infinite administrative
stuttering or refusal cannot satisfy the bridge. This transfers the mathematical
lemma. It does not yet prove Julia's lowering, the exporter, or a Rattle engine correct.

**Two-session experiment.** Choose `clamp` first, then `reverse!` on a sliced
vector. Draw the full simulation obligations before attempting either proof.
Transfer the existing function theorem without copying its mathematical proof.
Include a second vector sharing the same `Memory`, and a deliberately mismatched
method identifier. Defer `unsafe_wrap` and live handlers explicitly.

**Pass:** both contracts transfer through shared lemmas, and the mismatched image
is rejected. **Kill or narrow:** transfer requires assuming that either kernel
implements the other, or each method needs a new ad hoc simulation. A useful
negative result is the exact constructor or primitive preventing the bridge.
The next layer would add one throwing method under a real caller handler, with
payload and unwinding obligations stated afresh.

This follows the composition lesson of
[CakeML's verified implementation](https://cakeml.org/popl14.pdf): its end-to-end
result comes from connected proofs across runtime layers. CakeML supplies a
precedent, not a theorem that can be imported into AnTT.

## B2. Replace opaque startup images with checked initialization records

**Hypothesis.** A Base image can become the cached result of an explainable
initialization computation, with each borrowed table retired independently.
“No Julia process at runtime” and “no semantic dependence on an exported Julia
image” are different achievements.

The current image loans include method bodies, method-table structure, type
objects, layouts, generated bodies, inference answers, platform constants and
initial counters. Replacing only the lowerer does not reconstruct those objects.
Julia's own initialization documentation describes restoration of an existing
image as an alternative to constructing the initial environment. That is the
right conceptual distinction for this work too.
[Julia runtime initialization](https://docs.julialang.org/en/v1/devdocs/init/)

**New work.** Treat initialization as declarations and definition events with a
checked dependency order. Give each materialized table a provenance class:
primitive seed, evaluated Julia code, validated derived structure, or outstanding
loan. Keep platform facts and source-version facts distinct. A file digest can
identify bytes; it cannot establish that those bytes are the right Julia
environment.

The conjectured theorem is a replay theorem: replaying an accepted initialization
record from an explicit seed creates an environment related to the cached image.
The first relation can preserve identifiers exactly. Later, B4 can permit
representation changes. A schema checker that only validates field types is
useful, but is not this theorem.

**Two-session experiment.** Pick one small Base dependency island, such as tuple
iteration and a scalar predicate. List every reachable type, global, method and
primitive. Reconstruct its method table from declarations, with no imported
search tree; then check the same calls against the exported image. Record which
objects cannot yet be explained. Add malformed dependency order, a stale world,
and one omitted initializer as negative fixtures.

**Pass:** that island loads from an explicit seed, its lookup behavior agrees,
and the negative fixtures fail at a named obligation. **Kill:** the seed quietly
grows to include the whole previous image, or initialization requires executing
unchecked host callbacks with no recorded result. This experiment measures a
trust boundary, not an impressive file-loading percentage.

Full bootstrap is a later ladder: checked island; minimal Core; selected Base;
whole Base; optional parser/lowerer; inference. Each rung must say which source
meaning and which profile it realizes. It must not reopen D1 implicitly.

## B3. Make primitive rows a typed language with one verified interpreter

**Hypothesis.** The table that replaces Julia's C runtime can be a reusable,
first-order language rather than hundreds of independently maintained functions.
It could support execution, footprint analysis and resource accounting from one
definition.

This extends Q14, rather than inventing it. `Verbs.antt` already represents
primitives as finite `Do A` programs. `perform`, `touches`, `careful` and
`Metered.antt` interpret them in different ways. Their continuations are functions:
`load`, for instance, contains `Option Cell → Do A`. That is excellent for a
specification, but it is not yet serializable primitive code. The register reports
an eleven-construct first-order model and twelve sampled rows; it does not report
a compiler for the full primitive table.

**New work.** Use a typed register language with explicit branches and bounded
iteration. Its types distinguish Julia values, object references, offsets,
layouts, definition queries and host requests. Make effect summaries conservative
over all paths, not just the path traced on one input. A first-class call to Julia
must suspend into the ordinary machine; it must not reintroduce native recursion.

The conjectured theorem is interpretation preservation: translating a row to
this language and interpreting it produces the same outcome and state as its
existing `Do` program. A second theorem derives a sound over-approximation of
reads, writes and allocation. Generated code still needs its own correctness
argument; “generated from the spec” is not evidence by itself.

**Two-session experiment.** Freeze twelve rows across arithmetic, field access,
memory, definition queries and a host request. Include one error path, a loop and
an allocation failure. Write the smallest common instruction set that expresses
them, then prove preservation for one row from each family. Keep row-specific
helpers visible in the size count.

**Pass:** the shared interpreter discharges most structural obligations and the
remaining row proofs state semantics rather than machine plumbing. **Kill:**
most rows escape through unrestricted host functions, or the language must
duplicate Julia's full control system. Resource summaries must account for pure
work between verbs: C17 explicitly does not bound that work, frame creation,
tuples or immutable structs.

The compiler research can then evaluate staging this language. The kernel
question comes first: can the language remain small, executable and honest?

## B4. Give engines an observational memory contract

**Hypothesis.** Verne can support garbage collection, different allocation
strategies and fast library replacements by relating states through what Julia
can observe, without equating internal object names or all dead objects.

Two current results define the gap precisely. `Collect.nobody_sees` says that
if `careful` returns after objects were dropped, its answer agrees with `perform`
and the resulting heap remains related by `Dropped`. However, `careful` refuses
every `locate` operation. It is conditional safety, not a collector that can
continue every valid run. F39 separately records that `Engine.seen` exposes an
`Ending` containing a raw `Val`; that value may contain an object's internal name.

C19 gives a promising, limited empirical reason to separate identity from numeric
addresses. On the recorded documentation corpus, most pointer-to-integer uses
only compare with null or within one object. The corpus includes no packages.
D13 therefore proposes carrying a symbolic place through integer operations and
requesting a concrete number only when necessary. D13 is open, and the inspected
`State.antt` does not contain that extra integer form.

**New work.** Define a relation parameterized by an exposure record. Unexposed
objects may be renamed; reachable aliases and already disclosed observations
must agree. Returned values are related recursively, not erased: a returned
mutable object can be examined by the next caller. Roots include globals,
definitions, task states, pending requests and results, not just active slots.
Weak references, finalizer events and foreign pointers require explicit clauses.

The conjecture is preservation of observations under related executions, plus a
progress condition saying the collector does not turn a supported read into a
refusal. Memory injections in
[CompCert's memory model](https://compcert.org/doc/html/compcert.common.Memory.html)
are a precedent for relating different representations, not a drop-in Julia
model. [SL⋄](https://madiot.fr/files/popl2022.pdf) separates logical reclamation
from physical collection; adopting that insight does not require adopting its
whole separation logic.

**Two-session experiment.** A bounded model with allocation, aliasing, field
mutation, returned references, pointer offsets and delayed address disclosure.
Try deleting unreachable objects and renaming unexposed ones. Attack it with a
returned object, an address kept in an integer, and a definition that retains a
reference after the frame ends.

**Pass:** state and value relations survive these cases and make the exact
`locate` refusal boundary smaller. **Kill:** renaming changes an observable,
or correctness is obtained by discarding the returned value or refusing ordinary
operations. Do not promise globally unique `objectid` values: Julia documents
an identity-based hash, including the implication from `===`, not an injective
identifier for every object.
[Julia `objectid`](https://docs.julialang.org/en/v1/base/base/#Base.objectid)

## B5. Keep typed objects and byte views coherent under aliasing

**Hypothesis.** A hybrid memory model can preserve readable proofs about fields
while faithfully supporting the byte-level behavior that Base needs. The key is
one storage identity with multiple views, not two unrelated stores joined by
conversion routines.

The definition's typed values are attractive: a field proof need not unfold a
layout. But its own architecture report identifies the roughly 550-line
typed-value/byte bridge as a concentration of red-team failures. F38 found
observable mistakes in layout existence and layout sharing. The vector theorems
exclude two `Memory` objects wrapping the same bytes. Those are concrete reasons
to investigate representation now.

**New work.** Represent storage separately from the Julia wrappers that expose
it. A typed view carries a layout, offset, initialization information and a
relation to its storage. A byte write invalidates or updates every overlapping
view; a typed write has a specified byte interpretation. Define the permitted
observations for padding, invalid representations, uninitialized memory and
partial writes before claiming a round-trip theorem.

The proposed theorem is coherence: a read through any valid view agrees with the
common storage after writes through another valid view. This includes shared
`Memory` wrappers, and not merely two vectors sharing one wrapper. A complete
model also needs permissions and lifetime rules for foreign storage.

**Two-session experiment.** Specify a small matrix: integer memory, a struct with
padding, a string byte view, and two wrappers over one backing store. Include an
unaligned read, a partial byte write and a one-past pointer. Compare three designs
on these cases: typed canonical storage; byte canonical storage; typed storage
with explicit invalidated views. Measure proof obligations and unexplained
behaviors, not runtime speed yet.

**Pass:** one design explains all cases without contradictory typed and byte
answers, and its restrictions are expressible at the boundary. **Kill:** the
bridge assumes a universal encode/decode inverse for representations that can
contain invalid bits or padding.

[Cerberus](https://www.cl.cam.ac.uk/~pes20/cerberus/cerberus-popl2019.pdf) and
[VIP](https://pub.ista.ac.at/~msammler/paper/vip.pdf) are important adversaries for
D13: pointer/integer operations need an explicit provenance discipline, and
ordinary integer transformations can interact with it. These papers concern C;
their semantics must not be silently substituted for Julia's pinned behavior.

## B6. Carry dispatch evidence with library calls

**Hypothesis.** Base can be linked with checked evidence for method selection,
keeping the semantic kernel smaller than the search procedure that discovers
answers. This can also expose exactly when a library proof stops applying after
a world change.

The sibling RFC 05 material already separates a search from a certified checker
and warns that existential applicability does not determine every static
parameter used in a body. RFC02's `Rows.Judge` is an interface with `sub`,
`choose` and `fit`, whose outcomes include uncertainty. C14's 31% result on 5,588
recorded Base choices is evidence about those snapshots, not today's unsampled
main. A concrete call needs evidence that every competitor is inapplicable or
loses to the selected method by the applicable specificity rule. No-method,
ambiguity and uncertainty outcomes need their own certificates.

**New work.** Attach a selection certificate to a call dependency: selected
method, arguments, static-parameter bindings including unresolved parameters,
the visible method/binding environment, and evidence excluding competitors.
Keep applicability, parameter binding and specificity as distinct judgments.
A method-table extension preserves a certificate only if it preserves the
relevant visible world or passes an explicit noninterference check.

The conjectured theorem is linking preservation: replacing search with accepted
certificates yields the same selected method or declared uncertainty. This is
not a claim that rc1's specificity relation is transitive, nor that a type-theory
paper proves the production algorithm correct.

**Two-session experiment.** Freeze fifty recorded choices, stratified by ordinary
methods, `where`, ambiguity and unbound parameters. Use a separate checker to
validate proposed certificates. Insert an irrelevant method, a more-specific
method, a changed global binding and a too-new method. The certificate must either
remain justified in its original world or be rejected for a named reason.

**Pass:** correct certificates survive irrelevant changes, and relevant changes
invalidate them without consulting the answer they are meant to check.
**Kill:** a certificate is just a cached method number, or the checker treats
“gave up” as “no.” Completeness may remain limited to a declared fragment.

[Juliette](https://julbinb.github.io/files/papers/oopsla2020_juliette-world-age.pdf)
shows why fixed-world reasoning can justify optimizations in its core calculus.
Julia's current [world-age documentation](https://docs.julialang.org/en/v1/manual/worldage/)
also includes binding changes and captured task worlds, beyond what an old
method-only model should be assumed to cover.
[PLDI 2024 subtyping](https://janvitek.org/pubs/pldi24.pdf) supplies a tractable
restricted relation, not a replacement for conformance testing against rc1.

## B7. Separate inference used for speed from inference visible to programs

**Hypothesis.** Verne can retire large inference loans without implementing a
complete optimizing compiler first, by making each semantic dependency on
inference explicit and scoped to a profile.

The kernel has 78,153 stored answers, with effects, edges, inlining information
and image-code availability. It can also run Julia's inference as data, at a
reported substantial speed cost. By contrast, the definition's decisions page
states that some newly queried return types are answered with `Any`. `Any` is
conservative as a type approximation; it is not observationally equivalent to a
more precise type when a program prints or dispatches on the answer. The choice
belongs in a fidelity policy, not inside an unnoticed optimization.

**New work.** Divide queries by use: an unobserved optimization hint, a visible
reflection result, a result that chooses the representation of an empty
collection, or a staging decision for a generated body. For each, identify the
allowed result relation and cache key. The latter may need worlds, method
dependencies and source/image provenance. A certificate that a type contains all
results establishes sound approximation; an exact-profile query needs more.

The conjectured theorem is erasure for the first class: changing or deleting a
validated inference hint preserves observations when every hint-guided transformation
is independently proved to preserve the selected profile and invalid hints fall back.
Absence of direct guest reflection on the hint alone is insufficient. For visible
classes, the theorem instead relates execution to the chosen profile.
Generated functions remain ordinary computations subject to their own staging
and world restrictions; a cached body is not a license to skip those restrictions.

**One-session experiment.** Audit twenty existing queries, including the ledger's
previously incorrect stubs. For each write the dependency path to a visible
result. Make a table of what can be removed, recomputed by Julia-as-data, checked,
or must cause an honest refusal. Follow with a tiny two-version example in which
an inference answer changes after a definition, and a deliberately unsound
hint-guided optimization that the validator must reject.

**Pass:** every queried field has an identified consumer and a documented
replacement policy. **Kill:** “the compiler only uses this for performance” is
accepted without following the consumer, or `Any` is counted as exact agreement.
This direction depends on B6's world boundaries, not on a new JIT.

## B8. Make an upstream release a proof-transport problem

**Hypothesis.** Verne can become a library-verification platform whose proofs
travel with a precise semantic dependency graph across Julia releases. The
product would be a checked library image with a transparent list of what is
proved, tested, assumed or refused.

C16 reports that 21 of the 22 proved functions retained the same normalized
lowered code between rc1 and the surveyed nightly; only six did from 1.13.5 to
rc1. That is a reason to experiment, not evidence that upgrades are cheap.
Renaming generated symbols can preserve a method while a changed primitive,
type layout, method table or global binding changes its meaning.

**New work.** A proof artifact names both code and semantic dependencies. Give
an upgrade three routes: exact checked reuse when dependencies are unchanged;
proof transport through a verified translation; or a fresh proof. Extend the
already useful generated path lemmas with a manifest of the primitive and call
contracts on which each path rests. Imported theorem names alone are not a
dependency model if opaque tables have changed beneath them.

The conjectured theorem is conditional reuse: accepting an image plus a
dependency certificate entails the function contract under that image's
semantics. The useful idea from
[proof-carrying code](https://homes.cs.washington.edu/~mernst/teaching/6.893/readings/necula-popl97.pdf)
is separating an untrusted producer from a small checker. The proposed certificate
here is about library behavior, a stronger and different policy than the original
paper's safety examples. [Translation validation](https://cs.nyu.edu/home/people/in_memoriam/pnueli/transval-icalp98.html)
suggests validating individual transformations when a universal translator proof
would be disproportionate.

**Two-session experiment.** Pick three existing methods: one unchanged, one
with reordered temporaries and one with a real change. Include a fourth case
whose code is unchanged but a callee or primitive changes. Classify and validate
each without rerunning a broad numerical corpus. Keep exporter identity,
environment identity and behavioral equivalence as separate checks.

**Pass:** the first case reuses its proof, the second has an explicit transport
argument, and the last two fail reuse for the right reason. **Kill:** normalized
text equality is treated as semantic equivalence, or the proof inventory claims
the whole file when only one specialized signature is proved.

## Order and decision boundaries

Start B1 and B4 first: the proof bridge and the observation relation determine
whether later work composes. B5 supplies the difficult memory cases for B4.
B3 and B6 can proceed on small fixed fragments. Use B2 and B7 to retire named
image loans, then B8 to measure maintenance on those fragments.

| First deliverable | Decision it informs | Evidence that would stop expansion |
|---|---|---|
| One scalar and one mutating theorem transported across kernels | Whether to invest in the 22-function proof line | Each method needs an independent machine proof |
| A relation preserving returned aliases and exposed addresses | Whether GC and alternate layouts fit the engine contract | A normal observation distinguishes the related states |
| Twelve primitive rows in one typed language | Whether to make primitives executable data | Most semantics escape into unchecked helpers |
| A reconstructed Base island | Whether to pursue full bootstrap | The “minimal seed” contains the old opaque environment |
| An inference-consumer audit and one world-changing example | Which image loans may be removed | A supposedly irrelevant cache alters a visible result |

Nothing here approves replacing Verne's front end, choosing one machine as the
definition, changing catchable-limit behavior, or changing fidelity classes.
Those remain the decisions recorded as D1, D3–D5 and D11–D13. A result that
narrows a proposal or identifies a necessary refusal is a successful research
outcome.

## Sources and review scope

Local evidence is pinned, rather than described as current `main`. The initial
research worktrees started at Verne `732ed18035d54e8fc9571cda938da70623d82b65`;
the integrated dossier uses fetched main `5fe2a481ee298f6979b97a3b6b92508dcd4f9181`.
Neither is assumed to remain the latest upstream commit.

The following files were read in full or in the explicitly named sections. This
is a reading manifest, not a claim that their historical build results were
rerun.

| Snapshot | Files reviewed |
|---|---|
| `crutcher/verne`, `frontier/boot-julia`, `09a862eca05ecf21c493eda4b64742bd77bf71b1` | `docs/frontier/boot-julia/README.md` |
| `crutcher/verne`, `rfc02/trunk`, `a4f55d521435ec4a9c645ab980f81168913c354d` | Under `docs/frontier/rfc02/`: `README.md`; `register/claims.md`, `decisions.md`, `questions.md`; `register/findings.md` entries F38–F39 and neighboring index rows; `definition/ARCHITECTURE.md`, `DECISIONS.md`; `kernel/LEDGER.md`, `HOTTEST.md`, `SHAPES-IN-PRACTICE.md`, `asks.md`; `front-end/README.md`; `prove-base/CLAIM.md`, `LOG.md`; `readings/README.md` |
| Same trunk, inspected theorem and type text | `definition/src/Verbs.antt` (`Do`, `perform`, `touches`, `clash`); `Rows.antt` (`Judge`, `Choice`, uncertainty); `State.antt` (values, references, statements, endings); `Meaning.antt` (`view`, `Engine`, `seen`, `right`, `same_talk`); `Collect.antt` (`careful`, `Dropped`, `all_there`, `when_it_answers`, `nobody_sees`); `prove-base/antt/src/Local.antt` (`Of.under`, `returns`, `throws_`); `MemStatements.antt` (`Reverse_any`, `Search_any`, their alias restriction) |
| `napes/verne-research`, `d924b2a386c40d1e2adddbd55245b6cd2eefa24e` | `AGENTS.md`; `rfcs/02-the-machine/MASTER_PLAN.md`, sections 1–2 and start of 3; RFC 03, 05 and 09 `README.md`; relevant entries in `IDEAS.md`; opening of `papers/catalog.json` |
| `Verne-RFC02` standalone packet, README dated 2026-12-24 | `README.md` and `research/precedents.md`, relevant sections on observations, memory, worlds and proof composition. It has no Git revision in the inspected directory; use [sources.md](sources.md) for file digests |

Stable entry points for those Git snapshots:
[RFC02 trunk](https://github.com/crutcher/verne/tree/a4f55d521435ec4a9c645ab980f81168913c354d/docs/frontier/rfc02),
[Boot Julia](https://github.com/crutcher/verne/tree/09a862eca05ecf21c493eda4b64742bd77bf71b1/docs/frontier/boot-julia).
Sibling research reports are leads; their claims lose to inspected source and
later recorded counterexamples. In particular, their phrase “100% of ITree
superpowers” is not a demonstrated equivalence theorem.

Primary external sources were checked online on 2026-12-25: the linked CakeML,
CompCert, SL⋄, Cerberus, VIP, Juliette, PLDI 2024, proof-carrying-code and
translation-validation publications, and Julia's documentation. Publication
abstracts and the portions relevant to the claims above were inspected; this is
not a line-by-line audit of their mechanizations. Rolling Julia documentation
explains interfaces but does not replace the repository's pinned rc1 reference.
