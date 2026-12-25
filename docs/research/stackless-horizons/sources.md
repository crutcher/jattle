# Sources, revisions and limits of the evidence

Snapshot date: **2026-12-25**. This ledger records the initial local research and planning pass.
It added no product code and adopted no new reference semantics. Existing proofs and timings
were attributed to their source reports; no Verne, Rattle, AnTT or Julia proof, build or benchmark
was rerun for those research conclusions. The later [bounded follow-up](labs/README.md) records
its new AnTT and TypeScript artifacts and their separate warm-cache validation.

The working tree for the integrated result is `research/stackless-horizons-20261225`, initially
created from local main `732ed18035d54e8fc9571cda938da70623d82b65`, then based on fetched main
`5fe2a481ee298f6979b97a3b6b92508dcd4f9181`. Main and the existing research worktrees were read-only.
The permanent home of this packet remains undecided. Nothing was posted, pushed or merged.

## Evidence vocabulary

| Description | Meaning here |
|---|---|
| Inspected statement/source | The declaration or implementation was read at the named revision. This turn did not independently check its proof or execute it. |
| Reported proof | A pinned source records a successful checker run. Its theorem and explicit boundary are the evidence; it is not automatically a theorem about the binary. |
| Reported run/measurement | A pinned report supplies inputs, counts or times. Different corpora, profiles and revisions stay separate. |
| Literature precedent | A primary paper, artifact page or technical section was checked for the associated claim. Its artifact was not rebuilt, and its theorem is not transferred to Verne by analogy. |
| Proposal/conjecture | A new direction, contract, threshold, experiment or expected benefit in this dossier. It has not passed merely because it is written precisely. |
| Indexed | An item's title, status and route were inventoried. This is weaker than independently establishing all assertions inside it. |

The [coverage map](coverage.md) and [idea crosswalk](idea-crosswalk.tsv) deliberately use the last
distinction. All 311 register rows are accounted for as research directions. They are not 311
newly verified conclusions. Each dossier ends with its own detailed reading ledger.

## Pinned repositories and branches

The links below identify content even if a branch moves. Branch labels are descriptive, not an
instruction to merge them. The machine-readable companion is [source-snapshot.json](source-snapshot.json).

| Source | Commit | Role |
|---|---|---|
| [Verne main](https://github.com/crutcher/verne/tree/5fe2a481ee298f6979b97a3b6b92508dcd4f9181) | `5fe2a481ee298f6979b97a3b6b92508dcd4f9181` | Product baseline: SPEC, machine design, limits, CLI boundary and ADRs |
| [RFC 02 text](https://github.com/crutcher/verne/blob/36d6019b3f848d461247de0faa431fe55df4d411/docs/frontier/rfcs/02-the-machine.md) | `36d6019b3f848d461247de0faa431fe55df4d411` | The RFC itself, separate from later experiments |
| [RFC 02 trunk](https://github.com/crutcher/verne/tree/a4f55d521435ec4a9c645ab980f81168913c354d/docs/frontier/rfc02) | `a4f55d521435ec4a9c645ab980f81168913c354d` | Principal register, definition, foundations, readings, Base, lanes and walker evidence |
| [Boot Julia](https://github.com/crutcher/verne/tree/09a862eca05ecf21c493eda4b64742bd77bf71b1/docs/frontier/boot-julia) | `09a862eca05ecf21c493eda4b64742bd77bf71b1` | Host-Julia prototype and its explicit loans |
| [Engine contract](https://github.com/crutcher/verne/tree/d6d1c245637159cd26127b87cb037efb784cf159/crates/verne/eval/lemmas) | `d6d1c245637159cd26127b87cb037efb784cf159` | Relation-based engine and host-limit statements applied to the main machine |
| [Meaning branch](https://github.com/crutcher/verne/tree/30e52ad1ff0579a0dd0e3cca9b3511deca4c5430) | `30e52ad1ff0579a0dd0e3cca9b3511deca4c5430` | Source locator for the register's file/session semantics result |
| [Definition branch](https://github.com/crutcher/verne/tree/d0a39d5b180aa013052d8658b30902d67bc6c905) | `d0a39d5b180aa013052d8658b30902d67bc6c905` | Source locator; most definition inspection used the trunk copy |
| [Base proof branch](https://github.com/crutcher/verne/tree/5ddbcde16741ce56f6a5b4711aa41680ce3e1de1) | `5ddbcde16741ce56f6a5b4711aa41680ce3e1de1` | Source locator; proof interfaces were also inspected in trunk |
| [Walker branch](https://github.com/crutcher/verne/tree/930d24759017ee6d3bd2402527c39f49f3a6641b) | `930d24759017ee6d3bd2402527c39f49f3a6641b` | Saved runs, source mappings and recorded red-team corrections |
| [Lanes branch](https://github.com/crutcher/verne/tree/808ad42790b9eb817e464e821e307d5b5cf3001f) | `808ad42790b9eb817e464e821e307d5b5cf3001f` | Source locator for the negative speed result and narrower model proofs |
| [Frontier history](https://github.com/crutcher/verne/tree/d6f1552cff747761003292f2ed8141078f80cce7/docs/frontier) | `d6f1552cff747761003292f2ed8141078f80cce7` | Earlier RFCs and alternative directions, not current product inventory |
| [Limits and profiles RFC](https://github.com/crutcher/verne/blob/ea12f9859649f4372aec1e09293aed95653e1521/docs/frontier/rfcs/12-limits-and-profiles.md) | `ea12f9859649f4372aec1e09293aed95653e1521` | Adjacent resource-policy proposal and laws |
| [Sibling research repository](https://github.com/napes/verne-research/tree/d924b2a386c40d1e2adddbd55245b6cd2eefa24e) | `d924b2a386c40d1e2adddbd55245b6cd2eefa24e` | RFC 02 analysis, master plan, 21 idea records, processed reports and cross-RFC leads |

The sibling repositories were found at `/home/dev/src/napes/verne-research` and
`/home/dev/src/napes/Verne-RFC02`. The latter is not a Git checkout. The existing Verne research
worktrees are under `/home/dev/src/crutcher/jattle/.claude/worktrees/`. These paths are discovery
details, not dependencies of the dossier. A tracker memory archive was used only as a historical
locator; it does not supply current authorization or proof evidence.

### The standalone RFC 02 packet

`Verne-RFC02/README.md` labels itself **24 December 2026**; its `sources/revisions.json` also says
2026-12-24. It contains four design chapters, ten experiment cards, adoption gates, an independent
small Python model, Julia probes and a reading room. Its own README distinguishes proposed,
reported and run-in-packet evidence. We did not execute that model or those probes this turn.

This turn checked **all 66 entries** in its supplied `SHA256SUMS`; all matched. That establishes
consistency with the supplied manifest, not authorship, authenticity or correctness of the contents.

| File | SHA-256 |
|---|---|
| `SHA256SUMS` | `2a4c2cc8766c9363bdb48e007687a5587b2a40f8f4f89a0cfd12871b7bb4ee40` |
| `README.md` | `9002a0a89c8d7472665663676b1a26060b7c296cada634d7766ebc524ee19cef` |
| `sources/revisions.json` | `fe6606356491933d7adde6a050fd54cc8e05ef80decd2a1b807afdfba0fb11fa` |

The old packet's main pin is `73ee9c67aec3ed37f7980cf5d70b99c08f89bf5b`; its stale branch-integration
instructions must not be applied to this turn's main baseline. Paper reading copies are left in
the original packet; this dossier contains links and analysis, not another redistributed PDF archive.

## Live planning context inspected

The GitHub connector was used read-only for [entry issue #246](https://github.com/crutcher/verne/issues/246),
[state issue #39](https://github.com/crutcher/verne/issues/39) and recent state comments,
[machine issue #921](https://github.com/crutcher/verne/issues/921),
[compiler-stage plan #2191](https://github.com/crutcher/verne/issues/2191), and the three specific research
decisions below. These are mutable issue pages, read on the snapshot date; the pinned source
statements take precedence over an outdated issue summary.

| Decision | Constraint retained in this dossier |
|---|---|
| [#2239: two semantic machines](https://github.com/crutcher/verne/issues/2239) | A bridge remains work. The 100 `builtins.tsv` rows divide into 27 primitive rows and 73 host-written Base functions; do not treat all 100 as irreducible primitives. |
| [#2240: limits and catching](https://github.com/crutcher/verne/issues/2240) | External hard stops, catchable default limits and semantic depth are alternatives with different observations. Main's retained depth policy is not silently changed here. |
| [#2241: which lowered Base](https://github.com/crutcher/verne/issues/2241) | Current function proofs use Julia-lowered bodies. Verne lowering Base and checked cross-version transport are further obligations. |

No public work item was claimed. Historic STK/DEC/WU sequences and proposed merge orders are
source material, not a replacement for the current issue process.

## The results that matter

The main common source is the pinned
[claim register](https://github.com/crutcher/verne/blob/a4f55d521435ec4a9c645ab980f81168913c354d/docs/frontier/rfc02/register/claims.md).
Here, “register C1” etc. refer to that source, **not** to this dossier's compiler directions C1–C8.

| Reported result | Exact boundary retained |
|---|---|
| Main keeps both roots with exact result/process agreement | Recursion remains default; depth remains semantic; documented fuel is per activation. This does not establish a global work budget or a wholly stackless pipeline. |
| Register C1: finite looks at a file's tree, and sufficient-room progress | Research `session` theorem. The binary loop has no matching contract; parser depth, full tables and extremely deep printing remain limits inside the tree. |
| C2/C15: host limits and engine results | The host asks between moves. Time/memory inside one move is not bounded by that theorem. The engine-contract branch is distinct from this turn's main. |
| C4: decoded-state engine correctness | A decoder that performs execution can satisfy the claim. Semantic validity is not operational adequacy. The relation-based engine branch is a useful separate seam, not a cure for every cost or reconstruction gap. |
| C5: 22 Base functions; C6: one Rattle `gcd` | Small proof kernel, not yet the richer definition or executable kernel. Exception types are covered more narrowly than payloads; memory aliases have stated restrictions. The 550,256 `gcd` input pairs are a reported test, not this turn's run. |
| C7: 204/204 conformance outputs | Unproved Rattle kernel, roughly 28,000 lines; exported image has 2.3 million objects and 78,153 recorded inference answers. Known wrong outputs remain outside the corpus. |
| Boot toy: 203/204; with its front end interpreted, 202 agreements and one cutoff | Separate host-Julia prototype with loans for values, memory, dispatch, generated functions and inference. Do not attribute the Rattle kernel's 204/204 to this toy. |
| C8: walker laws and conformance | Unproved tool. Two earlier attacks found real errors; the last reported build had not received another independent attack. A serialized state can be trusted input unless replay is requested. |
| C9: general loop-batching speed thesis refuted | 26/30 translate; six reported larger-input wins, including a borderline rounded threshold, and four smaller-input wins. Of 12 sealed loops, ten translate and one wins. Instruction/model proofs do not turn this into broad performance success. |
| C16: 92.7% normalized-body stability, 21/22 proof functions stable from rc1 to one nightly | Corpus and normalization result. Earlier 1.13.5-to-rc1 comparison was 55.6% and 6/22. Neither is an equivalence proof for a new release. |
| C17: metered primitive programs preserve answers or refuse unchanged | Quantifies over programs using the verbs. Pure work, call frames, tuples and immutable structures are not all charged by the interpretation. |
| C18: 1,008 documentation examples: 380 agree, 541 refuse, 44 differ, 43 stop | Verne lowers user examples; Julia still lowered Base. The separate 233 selected tests yield 201 agreements and 32 refusals. Preserve all four categories and both denominators. |
| C19: identity/address queries in 1,008 examples | 220 examples ask `objectid`, 146 turn pointers into integers, 56 use them for more than the simple null/within-object pattern, and one exposes an address. The register's 98% is a usage observation, not 98% of all Julia programs. No package corpus was measured. |

Other decisive source boundaries are the conditional collector theorem that refuses `locate`,
the local-method theorem with terminal throws rather than live caller handlers, `Moves` requiring
distinct tasks and nonterminating moves, and the current missing guard against switching onto an
already-running task. The dossier's proposed experiments explicitly attack these boundaries.

## Primary literature checked

Primary links sit beside the claims they support in each dossier. The reading was targeted:
abstracts, project/artifact descriptions and relevant technical sections, not a complete audit of
every mechanization. The main clusters were:

| Cluster | Sources and their use |
|---|---|
| Effects and compositional semantics | ITrees, Plotkin–Pretnar handlers, Vellvm, Dijkstra monads, graded effects, CTrees, concurrent-memory interpretations, DimSum and guarded ITrees: candidate laws and explicit escalation conditions in S1–S7 |
| Library and heap semantics | CakeML bootstrapping, CompCert memory, separation logic with deallocation, Cerberus/VIP pointer models, Juliette/world age, proof-carrying code and translation validation: what B1–B8 still have to establish |
| Compiler construction | Partial evaluation, defunctionalization, local CPS/ANF, categorical compiler calculation, CompCert simulations, Alive2, verified allocation validation, Sourir, CoreJIT/FM-JIT and CakeML space costs: C1–C8's mechanisms and limitations |
| Useful verified interpreters | WasmRef-Isabelle: a practical verified fuzzing oracle is a plausible intermediate objective, distinct from beating a native compiler |
| Replay and exploration | rr, Whyline, DPOR, abstracting abstract machines, self-adjusting computation, equivalence-modulo-inputs testing and FoundationDB simulation: R1–R7's precedent and the extra semantic checks proposed here |

Rolling Julia and WGSL documentation was checked where used. Julia behavior must still be judged
against the repository's pinned reference and fidelity class, not today's rolling manual alone.
No claim of novel priority is made for combining these ideas.

## Review and validation of this packet

Three specialist agents researched semantics, Boot Julia and compilers; the parent researched
runtime/replay and integrated the portfolio. Work was limited to reading, web lookup and small
document operations, with CPU affinity used for local checking and a four-vCPU ceiling. No Bazel
build or benchmark job was launched. The repository's static gate did run its existing standalone
AnTT spec checks and law fixtures; these validate the repository tools, not the new research targets.

Independent cross-reading corrected substantive overclaims before integration:

- Equal guest behavior does not force identical resource cutoffs across engines.
- Termination transfer needs support, sufficient resources and a matching-progress argument.
- A losing dispatch candidate may be applicable but less specific.
- A hidden inference hint is safe only with validated, behavior-preserving transformations.
- Buffered IO needs a delivery protocol; replay needs scheduling choices when concurrency is added.
- Scheduler ownership and global termination must be specified before schedule reduction.
- Measured latency/stack fit and proved universal work bounds are different evidence.

`taskset -c 0 tools/shell/presubmit.sh --static` passed in 76.0 seconds on the final integrated run
(81.4 seconds on the initial run). It included the tool tests,
TypeScript checks, standalone AnTT spec checks, 26 law fixtures, ledgers, ADRs, profiles and generated
file checks. Existing crate-size warnings remain. The generated `answer_unfolded.ts` check explicitly
reports that it is not rerun without a Bazel goal-generation cycle; no such cycle was attempted.

Document-specific checks found 311 exact crosswalk matches to the pinned source, all 18 expected
topic counts, valid direction/experiment routes, 38 resolving local Markdown links, 13 existing
pinned source references, and valid JSON. All 30 direction IDs and seven experiment IDs are present.
The staged diff passes `git diff --check`.

A static presubmit is never the repository's full merge gate; no merge readiness is claimed for
this research packet.
