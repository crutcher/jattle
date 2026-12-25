# Coverage and dispositions

Research snapshot, 2026-12-25. This is a map from the earlier research into the present dossiers,
not a new work queue or an adoption decision. The [row-level crosswalk](idea-crosswalk.tsv) covers
all **311 proposals in all 18 families** of the pinned RFC 02 idea register. The tables below also
cover all **21 sibling RFC 02 idea files**, **E1–E10**, the **T/C/R/O laws**, **Q1–Q19 and B1–B5**,
and adjacent **RFC 01–13** directions.

**A route is a taxonomy assignment, not verification of the historical assertion.** Every register
title was reviewed for routing; selected underlying definitions and theorem statements received the
deeper review documented in the dossiers. This coverage pass reran no research proof, benchmark,
conformance corpus, or historical timing. Ordinary repository checks run during integration are
recorded separately in [sources.md](sources.md). In particular, neither `Taken` in the trunk register nor `checked`, `sent`, or
`verified-true` in the sibling index means “shipped and proved on current main.”

## Source identity and how to read the map

| Key | Pinned source |
|---|---|
| `T` | `crutcher/verne`, `rfc02/trunk`, `a4f55d521435ec4a9c645ab980f81168913c354d`; paths below `docs/frontier/rfc02/` unless stated otherwise |
| `V` | `crutcher/verne`, fetched `origin/main`, `5fe2a481ee298f6979b97a3b6b92508dcd4f9181` |
| `N` | `napes/verne-research`, `d924b2a386c40d1e2adddbd55245b6cd2eefa24e` |
| `F` | `crutcher/verne`, `scratch/frontier`, `d6f1552cff747761003292f2ed8141078f80cce7`, original `docs/frontier/rfcs/01–11` drafts |
| `L` | `crutcher/verne`, `origin/rfc/12`, `ea12f9859649f4372aec1e09293aed95653e1521`, `docs/frontier/rfcs/12-limits-and-profiles.md` |
| `P` | Sibling `Verne-RFC02` adoption-study archive; **README dated 24 December 2026**. It is not a Git checkout; its supplied `SHA256SUMS` and source revision files identify the packet. Integration verified all 66 manifest entries; see [sources.md](sources.md). |

The TSV preserves the exact source section heading, topic, and proposal title. `source_line` is a
one-based line in `T:register/ideas.md`, not a line in the TSV. `I001`–`I311` are identifiers added by
this dossier, in source order. `dossier_route` contains semicolon-separated direction or experiment
IDs. `dossier_treatment` describes how the dossier handles a lead; it is not an independent maturity
verdict. It deliberately leaves the 87 `Taken` rows as “prior adoption claim; maturity not inferred.”
Some old recipes are superseded while the problem they addressed remains open.

| Historical section | Rows | Interpretation here |
|---|---:|---|
| New | 36 | Proposed leads; no implementation implied |
| Parked | 96 | Deferred leads, with a narrower re-entry test where justified |
| Taken | 87 | A mixed set of plans, branch work, and main work; inspect the individual claim |
| Tried | 33 | Reported research results, including negative results and toy models |
| Refused | 15 | Preserve the reason; reopen only the narrower problem named in a dossier |
| Overtaken | 7 | Superseded recipes, not proof that the original obligation disappeared |
| Another RFC or main | 37 | Adjacent dependencies; mapping does not enlarge this research turn into their implementation |
| **Total** | **311** | **Every row has at least one route** |

The route namespaces are distinct from the source register's identifiers. For example, source
**blocker B1** is not research direction **B1**, and source **claim C1** is not compiler direction
**C1**.

| Routes | Dossier and meaning |
|---|---|
| S1–S7 | [Semantics and effects](semantics-and-effects.md): semantic view; handler composition; primitive interpretations; resource composition; host protocols; schedule semantics; closure/locality proofs and representation transport |
| B1–B8 | [Boot and library semantics](boot-and-library-semantics.md): proof bridge; checked initialization; primitive language; observational memory; coherent byte views; dispatch certificates; observable inference; release transport |
| C1–C8 | [Compilers and engines](compilers-and-engines.md): semantic and operational contracts; checked specialization; instruction algebra; local contification; reconstruction maps; physical space; world dependencies; qualified lane execution |
| R1–R7 | [Replay, analysis, and runtime](replay-analysis-and-runtime.md): replay evidence; explanations; schedule exploration; abstract analysis; bounded cooperation; evidence and mutants; incremental execution |
| X1–X7 | [Experiment catalogue](experiments.md): executable proof bridge; primitive language; representation/engine/reconstruction; trees under two hosts; version transport; replay/schedules; bounded cooperation |

## All 18 families

These counts use the register's own topic strings. Secondary routes in the TSV handle mixed items;
the family table is a reading guide rather than an alternative partition.

| Family | Rows | Main routes | What remains worth pursuing |
|---|---:|---|---|
| base | 11 | B1, B2, B7, B8, R6 | Prove and run upstream code, measure inference dependence, and transport useful proofs across releases. Library hand transcription is superseded. |
| control | 26 | S5, S7, C4, C5, R2, R5 | Restore complete caller context, unwind in bounded work, preserve pending outcomes, and make callback/reply ownership explicit. |
| dispatch | 13 | B6, C7 | A common judge and checkable world-dependent call evidence; no assumption that specificity is transitive. |
| endings | 13 | S1, S4, S5, R1, R5 | Distinguish Julia exceptions, refusals, host failures, and resumable resource stops under an explicitly chosen policy. |
| engines | 34 | C1–C7, B1, S1 | Establish progress and operational adequacy as well as semantic refinement; then specialize and reconstruct. |
| gpu | 12 | C8, S6, R6 | Keep platform work deferred until a declared workload and instruction-level fidelity contract pass. Fair lane models do not establish GPU memory semantics. |
| limits | 24 | S4, C6, R5 | Separate guest limits, execution budgets, physical capacity, and cooperative latency; finish the end-to-end bounds. |
| meaning | 29 | S1–S4, B1, B4, B7, C1 | Connect a plain-data definition to interactions and executable engines without losing divergence, inference, or identity observations. |
| memory | 17 | B4, B5, C5, C6, S7 | Prove representation changes through reachable objects and roots; handle addresses, aliases, finalizers, and weak references explicitly. |
| primitives | 19 | B2, B3, S3, C3, R5 | Make primitive rows reusable programs, with independent agreement tests and a foreign-symbol boundary. |
| process | 11 | R6, X1, X4, X7 | Retain forecasts, negative results, second-consumer gates, and small additive experiments; old merge instructions are historical. |
| proofs | 30 | B1, B8, S3, S7, R6 | Reuse method contracts under real callers; audit statements, transport code proofs, and expose coverage at the actual execution boundary. |
| speed | 18 | C1–C8, R7 | Checked specialization and qualified batching remain plausible. The failed generic loop-speed claim stays failed. |
| tasks | 9 | S5, S6, R3 | Specify task creation, state ownership, enabledness, schedules, and races before promising all-order results. |
| testing | 19 | R6, B6, X1–X7 | Attack correlated spec/implementation mistakes, use independent oracles, and test statement-level refusals and effects. |
| tools | 11 | R1, R2, R4, R6, B1 | Improve the existing walker into checked replay and explanations; connect program proofs to a maintained execution path. |
| types | 4 | B6, B7, R4 | Preserve certified subtype evidence and type-store growth laws; distinguish useful analysis from Julia-visible inference. |
| other | 11 | R6, B1, B2, B6–B8 | Retain external dependencies and fidelity canaries without presenting routine tooling or Julia patch work as new stackless research. |

## Maturity: the distinctions that change the next experiment

“Shipped” below means present on pinned `V`, not that every surrounding feature is complete.
“Research result” means an existing branch theorem or recorded experiment with its stated scope.
Every new theorem target in this dossier remains proposed.

| Class | Evidence and boundary | Consequence |
|---|---|---|
| Shipped | `V:docs/design/machine.md` describes two evaluator roots, exact result/process agreement, explicit callers, and event streaming on both roots. The machine retains the recursive evaluator's per-activation fuel and depth semantics. | Do not propose merging the original seven-branch machine stack, shared fuel, or streaming as though all were still the same pending change. |
| Research result | `T:register/claims.md` reports richer definition laws, primitive metering, local Base proofs, commuting moves, and walker experiments. The linked statements have different domains. | Reuse their precise premises. A proof on a model or proof-only evaluator is not a theorem about the shipped binary. |
| Proposed | The bridge, first-order primitive language on a representative table sample, observational engine relation, reusable second-host proofs, and checked release transport. | These are the main new experiment targets, not accomplished features. |
| Deferred | Native JIT, generic runtime ITrees, guest continuations, general multi-language linking, unrestricted choice/guarded semantics, browser/GPU platform work. | A named client, measurable bottleneck, and a small distinguishing experiment must reopen them. |
| Superseded | Automatic removal of the large native stack, absent M-types, the third `ApplyIterate` destination recipe, and the claim that a plain-data continuation automatically supplies all ITree/Vellvm/DimSum capabilities. | Retain the underlying problems; replace the unsupported derivations. |

There are three especially consequential corrections. First, `N:rfcs/02-the-machine/MASTER_PLAN.md`
overstates “100%” ITree, Vellvm, and DimSum capabilities: one replay protocol proves neither
all-host equivalence, a whole LLVM semantics, nor modular multi-language linking. Second, the
AnTT M-type implementation and `T:foundations/src/Itree.antt` supersede the absence-of-coinduction
premise. Third, `T`'s research policy of external, uncatchable limits does not decide `V`'s policy:
`T:register/decisions.md` D4 explicitly leaves that disagreement open. S1–S7 explain the smaller
claims that can be tested without adopting those overclaims.

## All 21 sibling RFC 02 idea files

Each row names `N:ideas/VRN-RFC02-NN.md`. The sibling's front matter is historical: 01–02 say
`sent`, 03 says `checked`, and 04–21 say `lead`. The table summarizes the actual finding and next
step, then records the present route. It does not silently promote the sibling's confidence labels.

| ID | Original direction | Disposition and correction | Routes |
|---|---|---|---|
| 01 | Explicit activation machine and streaming | **Part shipped, old recipe superseded.** Current main keeps two roots and per-activation fuel; the old single shared budget is not its semantics. | B1, S1, S4, X1 |
| 02 | Merge machine stack before speed stack | **Superseded integration plan.** Reconcile against pinned main, not the old branch ordering. Preserve benchmark rebaselining as an evidence obligation. | R6, C1 |
| 03 | Whole-call lemma and fuel monotonicity by splitting | **Research obligation partly supported by later results.** A split theorem must match the actual fuel policy; the old zero-induction recipe is not a proof for arbitrary calls on present main. | S4, S7, B1 |
| 04 | No recursive host re-entry | **Retained boundary discipline.** Higher-order Julia code and explicit calls avoid hidden stacks; actual foreign callbacks still require parent context, roots, ownership, and shared-budget rules. | S5, C4, R5 |
| 05 | Compact caller/slot arena | **Proposed representation experiment.** The forecast of 12–16 MB at 100,000 calls is not a new measurement. Prove disjoint ranges, lifetime, reconstruction, and actual space costs. | C5, C6, X3 |
| 06 | Restore caller code/PC before delivery | **Live obligation before handlers.** `V:crates/verne/eval/src/eval_ir.rt` restores frame/world before `deliver`, but code/PC/fuel only on success. An uncaught terminal failure hides this today; handler attribution needs the full caller context. | S7, C5, X1 |
| 07 | Retire the 1 GiB thread and host exemption | **Superseded as an immediate consequence.** The recursive root, parser, lowerer, value operations, and host path must be accounted for before removing the stack provision. | R5, C6, X7 |
| 08 | Worklist printers for deep values | **Retained end-to-end requirement.** Extend the audit to clone, equality, destruction, serialization, and error formatting; exact old line numbers and cycle costs are historical. | R5, C6 |
| 09 | Factor moves and split the eval crate | **Adjacent proof-engineering work.** Old line counts and a forecast reproof time do not establish today's bottleneck. Measure only in a later authorized implementation turn. | B1, R6 |
| 10 | Convert/typeassert/new as ordinary IR calls | **Retained principle.** User-extensible conversion must not become an opaque recursive host callback; prove the supported lowering sequence and its errors. | B3, C4, S7 |
| 11 | Asymmetric resumption algebra | **Reopen narrowly.** Typed request/reply remains useful; missing M-types and automatic finite-prefix `eutt`/sandbox claims are unsupported. Compare two hosts and a second effect. | S1, S2, S5, R1, X4 |
| 12 | `Unwinds` seam, handlers, emitted snapshots | **Retained problem, recipe must follow current lowering.** A throw handled by an outer caller is not an isolated terminal throw; mutable payload serialization needs an explicit observation policy. | S7, R2, X1 |
| 13 | Third `Dest::ApplyIterate` continuation | **Rejected/superseded recipe.** `T` refused this extra destination in favor of ordinary Julia code. Reopen only for a demonstrated operation that cannot use that route. | B3, C4 |
| 14 | Total step, definition growth, closure containment | **Useful assumptions to verify, not automatic invariants.** Growth can change method visibility; captured mutable cells, callbacks, worlds, and handler scope need a relation. | S7, B6, C7 |
| 15 | Zero native call-frame bytes unlock wasm | **Superseded shortcut.** It describes the explicit-call path only; retained recursion and surrounding input-driven traversals defeat the whole-runtime conclusion. | R5, C6, X7 |
| 16 | Tasks, deoptimization, and checkpointing “superpowers” | **Proposed products with separate obligations.** Task creation and enabledness, complete replay inputs, and reconstruction certificates are missing bridges, not free consequences of data frames. | R1, R3, C5, C7, X6 |
| 17 | Per-statement `codelocs` side table | **Retained inspection seam.** Exact source positions need provenance through lowering and transformations, and the correct call-site convention on errors. | R2, C5 |
| 18 | Lowered exception protocol and tagged finally | **Oracle-backed lead, not complete current-main support.** Check nested handlers, scope restoration, double leave, rethrow, cleanup replacement, and limits during unwinding. | S7, R6, X1 |
| 19 | Pipe/pty order and one-task I/O shim | **Streaming shipped; task shim still a scoped proposal.** Current main already streams both roots. Failed writes and observable locks/tasks prevent treating all I/O as a blind trace. | S2, S5, R5 |
| 20 | Mutation runner and machine/fuel plants | **Retained testing direction; runner-port recipe historical.** Use the current tools and statement-specific mutants, including correlated mutations and independent Julia checks. | R6, X1–X7 |
| 21 | Scratch spans, reply errors, flat handlers, task driver | **Proposed layout and protocol alternatives.** Spans need lifetime/generation/rooting checks; typed replies do not alone establish blame, host fidelity, or safe multi-task ownership. | S5, C5, C6, R3 |

## Adoption packet: experiments and laws

`P:README.md` calls its new theorems, thresholds, and adoption gates **proposed**. Its small Python
IR model is not a Verne measurement, and its AnTT smoke source is not a checked Verne proof. Later
`T` results answer parts of the packet; they do not retroactively validate the packet's whole plan.

| Packet experiment | Dossier route | What the later evidence changes |
|---|---|---|
| E1: same call under two profiles | S4, R5, X7 | Preserve the profile-injection mutant, including resumed and with-bodies paths. Run it against the actual chosen fuel policy. |
| E2: honest outcomes/resource laws | S4, S7, R6, X7 | Separate explicit Julia overflow from host denial, and keep D4 open. A classifier recipe is not the later typed-stop design. |
| E3: source refinement for two real calls | B1, S7, X1 | Existing `Local` and small Base proofs give a starting point. The missing target is their connection to the richer definition and a runnable proved engine. |
| E4: collection mid-call | B4, B5, C5, C6, X3 | `Collect.antt` is conditional observational evidence. Root completeness, progress, physical capacity, addresses, and pending payloads remain separate obligations. |
| E5: unwind/worlds/delivery failure | S7, C5, R5, X1 | Preserve the caller-delivery failure test and pauses during unwinding. Current main's terminal exceptions do not settle handler semantics. |
| E6: one compiled block | C1, C2, C7, X3 | Existing same-meaning replacement gives a semantic foothold. Require productive matching, guards, no duplicated effects, and a named cost contract. |
| E7: read and foreign callback | S5, R1, X4, X6 | A recorded transcript is only one host interaction. Test scoped, one-shot replies, callback resource inheritance, native roots, and refusal. |
| E8: first-class ITree fork | S1, S2, X4 | M-type trees and generic handler laws now exist. The outstanding experiment is the second interacting proof, not another construction of a toy tree. |
| E9: storage and proof engineering | C5, C6, X3, X7 | Compare physical layouts behind one meaningful relation; preserve captured cells and pending roots. Old deep-recursion wins do not imply shallow-call speed. |
| E10: adversarial proof audit | R6, all X experiments | Retain negative results and spec/code/coordinated mutants. A correct theorem can still be too weak to certify the intended product. |

The law IDs below refer to `P:design/03-laws.md`. These are not the dossier's R1–R7 direction IDs.

| Packet law | Route | Premise or distinction that must survive |
|---|---|---|
| T1: temporal split | S1, S4, R1 | Compose paused active states, not runs that permanently convert slice exhaustion into termination; preserve residual execution allowance. |
| T2: whole-file composition | B1, S1, R5 | Include stage transitions and drained output in the invariant; a positive/progress condition is separate from the safety equation. |
| C1: interior plus boundary | S7, B1, C5 | Plug return, delivery failure, escaping throw, request, and stop into the caller context. An outer handler can change an isolated throw into continued execution. |
| C2: `inc` reused twice | S7, B1, S4 | Quantify over arguments, admissible worlds, heap/body relations, and sufficient resources; a single result of 42 is only a fixture. |
| R1: more fuel | S4 | Preserve the chosen accounting policy and residual budget. A theorem for no-body evaluation is not automatically the with-bodies theorem. |
| R2: more room | S4, C6 | Increase room from the same state; extending callers and increasing room together is a different theorem. |
| R3: combined resource independence | S1, S4, C1 | Preserve Julia outcomes under an explicit limit policy; refusals and resource stops need their own stability classifications. |
| R4: output-prefix law | S1, S4, R5 | Denial emits no new guest event; trace blindness under one step function does not prove cross-budget prefix preservation. |
| Resource rectangle/common upper bound | S4, C6 | A deterministic fixed path and simple guards can give a least pair. General monotonicity gives only an upper set; physical profiles may lack an available join. |
| Directed finite observations | S1, S6, R5 | Distinguish return, input block, refusal, and silent divergence; use cofinal observations and legal reply strategies. |
| O1: observational contract | B4, B5, C1 | Include subsequent interactions, aliases, worlds, identity/address observations, required errors, and the selected fidelity class. |
| O2: optimized multistep refinement | C1, C2, C5 | Require progress or well-founded administrative stuttering, and all exit paths; trace inclusion alone permits false termination. |
| Strict versus sufficient-resource costs | C1, S4, R1 | Same guest behavior does not imply identical cutoff under equal numeric budgets. Exact replay needs reference charging or an explicit restriction. |

## The register's questions and blockers

Status is copied from `T:register/questions.md`. Four questions are **answered** there; recording
them as open would discard useful later evidence. An answered count or model theorem still has its
recorded denominator and scope.

| Register ID | Status | Obligation and route |
|---|---|---|
| Q1 | open | Tree values versus flat engine words: B4–B5, C1, C5–C6, X3. Measure decoding and coherent byte access. |
| Q2 | open | A defensible method-choice rule: B6, C7. Compare common queries and preserve ambiguity evidence. |
| Q3 | answered | Main settled 31% of 5,588 recorded Base choices, none wrong, at the source's pin: B6, R6. This is not full dispatch coverage. |
| Q4 | answered | Generic primitive verb/cell metering exists: S4, R5. Pure computation within a row remains uncounted. |
| Q5 | open | Legal answers to guest-visible inference: B7, S1. Ordinary analysis cannot choose them silently. |
| Q6 | open | Compile graphs rather than interpret them: C2, C3, C8. Preserve the failed interpreted-loop baseline. |
| Q7 | answered | Compiler code need not remain outside the definition; D10 withdrew that alternative: C3, C4. |
| Q8 | open | Cost of a Julia release to existing proofs: B8, C2, C7, X5. Distinguish identical-code reuse from validated semantic transport. |
| Q9 | open | Hidden hash/address/clock input: R1, B5, S5, X6. Replay completeness is a claim to attack. |
| Q10 | open | Startup cost of thousands of methods: B2, C7. Check lazy loading against initialization/world dependencies. |
| Q11 | open | C symbols as verified code or host requests: B3, S5, R5. Keep a per-symbol ledger. |
| Q12 | open | Second effect/second host proof savings: S1, S2, X4. Existing direct-data wins measured programs that asked nothing. |
| Q13 | open | Every actual binary byte, including nontermination: R5, S1, X7. A proxy theorem and `ghost told = ⊤` are not the same guarantee. |
| Q14 | open | Primitive programs as first-order data: B3, S3, C3, X2. The eleven-construct model and twelve paper rows motivate a preselected sample with executable interpretations and connecting proofs. |
| Q15 | open | Equivalence up to names, addresses, and garbage: B4–B5, C1, S7, X3. The later no-renaming deletion result does not solve arbitrary relocation. |
| Q16 | open | Definition agreement on unchosen programs: B1, R6. Keep its own, attacker, and main corpora separate; inspect the reported wrong cases. |
| Q17 | answered | Own parser/lowerer in front of Base: B1, B2, R6. 380/1,008 agree, 541 refuse, 44 differ, 43 stop; this is not the kernel's 204/204 result. |
| Q18 | open | Main's 100 builtin rows versus primitives/Base: B1, B3, X1. 27 primitive rows and 73 Base functions require different bridge arguments. |
| Q19 | open | One 315,000-question dispatch bank: B6, C7, R6. Shared tables can find differences but also share a bug; retain an independent oracle. |
| Blocker B1 | open | No proved runnable interpreter of the rich definition: direction B1, C1, X1. |
| Blocker B2 | open | Own lowering accepts 25% of 13,273 Base statements: B1, B2, B8; individual lowering work remains outside this planning turn. |
| Blocker B3 | open | No ordinary execution starts another thread: S6, R3. Two manually assembled thread states do not deliver task support. |
| Blocker B4 | open | Handler port absent from pinned main: S7, B1, X1. Bridge exceptions before claiming arbitrary caller reuse. |
| Blocker B5 | open | 128/438 primitive rows absent, plus reflection/closure/FFI/lowering gaps and type-printing failure: B2, B3, B7, R6. Choose rows by unselected client demand. |

These routes preserve the open decisions D3–D6 and D11–D13. In particular, fixed floating answers,
method winner rules, object numbering, and pointer-derived integers are not quietly ratified by a
proof experiment. S7's univalence subsection also distinguishes transporting facts across a known
equivalence from proving the operation and observation simulations that make it useful.

## Adjacent RFC 01–13

The first eleven source drafts live under `F:docs/frontier/rfcs/`; `N:rfcs/*/README.md` provides
later, sometimes stale, synthesis for RFC 01–12. Their status headlines are not used as a current
inventory. For RFC 13 no standalone local RFC file was found: the source is the compiler-stage
design described by `T` D10/Q7 and [issue #2191](https://github.com/crutcher/verne/issues/2191),
read 2026-12-25. That issue describes an `XCode`/`Semantics`/`Env`/bound-write plan against
`f0584229`; some related renaming has since landed, so “nothing built” in the old issue is not a
current whole-stage verdict.

| RFC | Adjacent direction | Dossier boundary |
|---|---|---|
| 01: honest outcomes | Julia errors, unsupported behavior, limits, and exception values | S4–S5, S7, R5. Preserve the unresolved catchable-depth choice; do not reuse the old classifier as the final outcome design. |
| 02: machine | Explicit frames, roots, handlers, effects, and caller composition | B1, S1–S7, C1/C4–C6, R1–R5. Extend the already present machine through precise bridges. |
| 03: heap/state | Logical heap, reclaiming representation, state interfaces | B4–B5, C5–C6, S7. Lenses/setters ease updates; they do not establish collection or alias fidelity. |
| 04: reference/coverage | Supported lowering and whole-program refinement | B1, B8, R6, X1. The old “54% escapes” headline is not a remeasured present-day statistic. |
| 05: Stage B types | Search/checker, binding evidence, applied types, specificity | B6, C7. Use current certified decisions; inference, applicability, parameter binding, and winner selection are separate obligations. |
| 06: observable inference | Partial guest-visible query versus optimization facts | B7, R4. Refusal is honest but not a permanent completeness result; array-shape analysis is a separate possible client. |
| 07: staged top level | Macro evaluation, hygiene, worlds, eval/include | B2, B6, C7, S5, R7. Model world-sensitive dependencies and runtime lowering; old Base census counts do not prove all future packages. |
| 08: fidelity | Exact/profile/relational observations, versioned numerics and hashing | B5, B8, C1, R1, R6. Name the selected profile and intentional differences; byte equality is not always the right relation. |
| 09: foreign/text | Symbol ledger, UTF-8 Char, Unicode, regex subset, external capabilities | B3, S5, R5. A bounded regex subset or verified text table does not establish an arbitrary C interface. |
| 10: performance | Representation tiers, dispatch indexing, native/AOT/JIT options | C1–C8, R7. Rebaseline and require progress/cost/guard contracts; broad Julia-speed competition remains unestablished. |
| 11: program proofs | Hoare-style client proofs and published execution semantics | B1, S3, S7, R6. Connect the demonstration to maintained execution and explicit resources; use a second caller before choosing a large logic. |
| 12: limits/profiles | Per-host hidden policies, monotonicity, stack fit | S4, C6, R5, X7. Keep logical sufficiency, empirical frame sizes, and proved physical capacity distinct. |
| 13: compiler stage | CodeInfo embeds into XCode; passes preserve semantics; original CodeInfo remains for reflection | C2–C5, C7, B1. D10 places XCode in the definition; erase is a specification bridge, not a required runtime detour. Validate each planned pass and its environments. |

## Reopening decisions without erasing the negative evidence

| Earlier disposition | Narrower reopening and stopping condition |
|---|---|
| Trees lost a three-fact proof-size comparison | S1/S2 and X4 test real interaction under two hosts and an added effect. Stop if the second client still adds ceremony without reusable obligations. |
| Quotient/choice/guarded trees refused | S1 keeps representatives and relation-based weak laws; S6 uses schedule input first; S7 tries a higher-order client first. A general quotient-bind construction, fairness semantics, or guarded recursion must solve a demonstrated problem. |
| Graded costs and broad categorical machinery refused | S3/S4/C3 use one finite syntax with a second useful interpretation. Stop if effect/space summaries cannot compose over real rows or simply duplicate the evaluator. |
| Separation logic refused | S7 tests a captured mutable cell and an adversarial callback under a local contract. Introduce ownership or a richer logic only if the existing locality relation cannot state the needed boundary. |
| Univalence suggested for memory/layout | S7/C6 start from a proved quotient/view equivalence and explicit operation squares. Raw buffer layouts are not equal merely because both can encode a stack. |
| Generic loop batching failed | C8 restricts the workload and records deoptimization and fallback first. Do not relabel the old 6/30 result a general speed win. |
| A data state supposedly makes tasks/replay automatic | R1/R3/S5 add logged-input completeness, reply ownership, task creation, enabledness, and independently checked witnesses. Stop at the first unmodeled observation or state owner. |

## Source review and document checks

This coverage pass reviewed the following source files, with deeper theorem inspection recorded in
the four dossiers. Brace/range notation denotes every listed member, not an unbounded directory scan.

- `T:register/{ideas,questions,decisions,claims}.md`: all idea titles and statuses, selected rationales, all
  questions/blockers/decisions, and the relevant claim statements. The TSV is derived only from the
  pinned `ideas.md`, not from a live issue list.
- `N:ideas/VRN-RFC02-{01..21}.md`: front matter and their Question/Finding/Next/Evidence bodies.
- `N:rfcs/{01-honest-outcomes,02-the-machine,03-heap-and-state-interfaces,04-reference-semantics-and-coverage,05-stage-b-types,06-inference-as-semantics,07-staged-top-level,08-fidelity-charter,09-foreign-surface-and-text,10-performance-runway,11-proofs-about-programs,12-limits-and-profiles}/README.md`:
  opening architecture, disposition, and cross-RFC sections, used as leads.
- `F:docs/frontier/rfcs/{01-honest-outcomes,02-the-machine,03-heap-and-state-interfaces,04-reference-semantics-and-coverage,05-stage-b-types,06-inference-as-semantics,07-staged-top-level,08-fidelity-charter,09-foreign-surface-and-text,10-performance-runway,11-proofs-about-programs}.md`:
  titles, proposal boundaries, and selected sections; RFC 02 received the detailed dossier review.
- `L:docs/frontier/rfcs/12-limits-and-profiles.md`: complete proposal and its limits/profile laws.
- `P:README.md`, `P:design/03-laws.md`, and `P:plan/experiments.md`: complete packet scope,
  strengthened law statements, and ten experiment cards. `P:design/04-itrees.md` and the source
  theorem modules are covered in S1–S7's review ledger.
- `V:docs/SPEC.md`, `V:docs/design/machine.md`, and selected return/delivery paths in
  `V:crates/verne/eval/src/eval_ir.rt`: current-main boundaries that invalidate old recipes.
- The four research dossiers and the root experiment routes were checked for identifier consistency.

Document checks require exactly 311 unique source lines and row IDs, exact preservation of status,
topic and title, the 18 topic counts above, and only defined S/B/C/R/X routes. These are checks of
the crosswalk's integrity, not of the 311 underlying proposals. No executable source was changed.
