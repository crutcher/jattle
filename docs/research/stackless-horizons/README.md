# Research directions for a stackless Verne

**Provisional:** these directions may need new RFCs or mapping to existing ones. See
[status and proposed RFC placement](PROVISIONAL.md). Publishing this branch does not adopt the design.

Research snapshot, 2026-12-25. The dossiers are proposals and experiment designs, not adopted
architecture or a replacement for the GitHub work queue. The user requested a local research
worktree; the permanent home of these documents is deliberately undecided.

**Latest: [bounded follow-up and checked artifacts](labs/README.md).** X1 now has a symbolic bridge
between the actual signed-comparison primitives. X3 has a checked reconstruction model and
executable negative controls. X2 has twelve pinned primitive rows and checked comparison/copy
fragments that expose aliasing and partial-failure obligations. These labs do not establish
whole-machine refinement. The [design notes](labs/design.md) give completion gates and effort ranges.

**The strongest direction is to make one small execution semantics support several independently
useful products: an interpreter, proofs of upstream Base, checked specialization, replay, and
analysis.** The difficult work is connecting their contracts. Explicit frames make those connections
possible; they do not establish them.

Start with [the experiments](experiments.md) for what to try next. The research dossiers are:

| Dossier | Question |
|---|---|
| [Semantics and effects](semantics-and-effects.md) | Where do ITrees, categorical laws, and modular effect interpretations actually reduce proof work? |
| [Boot and library semantics](boot-and-library-semantics.md) | How can upstream Julia code run and acquire useful proofs without hiding the kernel's remaining obligations? |
| [Compilers and engines](compilers-and-engines.md) | How can an unlike, faster engine preserve meaning, progress, resources, and reconstruction? |
| [Replay, analysis, and bounded execution](replay-analysis-and-runtime.md) | What new tools become possible when the entire continuation is inspectable? |
| [Coverage and dispositions](coverage.md) | Where did every research family, the 21 sibling RFC 02 ideas, and the ten foundation experiments go? |
| [Sources and evidence](sources.md) | Which revisions were read, what was checked this turn, and what remains only a reported result? |

## The bets worth placing first

1. **Bridge the three islands of verification.** Reuse one Base-function proof in the richer
   definition, then execute that definition through a proved implementation. Start with one scalar
   function and one mutation/exception case. This closes a more consequential gap than a larger count
   of isolated function proofs. See B1 and experiment X1.
2. **Make primitive programs reusable data.** A first-order language for primitive rows could supply
   execution, effect footprints, resource accounting, weakest preconditions, and residual code from
   the same syntax. The test is a varied, preselected row sample and a second interpretation, not a
   beautiful framework. See B3, S3, C3, and X2.
3. **Make representation freedom precise.** Relate reachable objects, aliases, identity observations,
   pointer-derived integers, errors, and later interactions. Exact whole-state equality forbids useful
   implementations; final stdout alone permits incorrect ones. See B4–B5, C1, and X3.
4. **Give ITrees the experiment they have not had.** Keep the data machine. Prove one interacting
   method under two hosts, then add a second effect. Measure the marginal proof cost against direct
   request/resume reasoning. See S1–S2 and X4.
5. **Turn Base updates into checked proof transport.** Validate changes between two lowered bodies,
   starting with harmless administrative differences. Bind each certificate to the code, primitive
   contracts, world assumptions, and fidelity profile it actually concerns. See B8, C2/C7, and X5.
6. **Build a replayable semantic laboratory.** One run should explain an aliasing bug, expose a bad
   schedule, and supply a small independently reproducible counterexample. The new work is evidence
   completeness and checked explanations, since a walker already exists. See R1–R3 and X6.
7. **Make interruption and space part of executable adequacy.** A total semantic step can contain
   expensive pure work; removing guest call recursion does not bound parsing, copying, printing,
   destruction, or a host callback. See C1/C6, R5, and X7.

These bets reinforce each other. A modest, independently useful result is required at each arrow:

```mermaid
flowchart TD
  P["Julia source and pinned lowered Base"] --> M["Plain-data execution definition"]
  M --> B["Reusable method proofs"]
  M --> E["Related executable engines"]
  M --> T["Interaction-tree view"]
  M --> R["Replay and exploration"]
  V["Primitive programs and checked interpretations"] --> M
  V --> A["Analysis and effect footprints"]
  A --> E
  B --> U["Checked library updates"]
  E --> D["Reconstruction for debugging and GC"]
  D --> R
```

An arrow is a research obligation, not a claim that the bridge already exists.

## What the evidence now supports

The RFC's original migration is no longer the pending decision. At the inspected main revision,
the stack machine and recursive evaluator coexist; the recursion remains the default, and depth
remains semantic. Streaming through an observer exists on both. The research branch's alternative
limit policy is still open. The three live design questions are
[the machine bridge](https://github.com/crutcher/verne/issues/2239),
[catchable limits](https://github.com/crutcher/verne/issues/2240), and
[which lowered Base to prove](https://github.com/crutcher/verne/issues/2241).

The RFC 02 register reports 22 proved Base functions, but on a smaller proof kernel. It reports
204/204 conformance programs on the Rattle kernel, but that kernel is unproved and consumes an
image containing recorded inference answers. Its front-end experiment is a different result:
380/1,008 documentation examples agree, 541 are refused, 44 differ, and 43 stop in the kernel.
Those denominators must not be merged into one coverage score.
[Pinned evidence](sources.md#the-results-that-matter).

The negative results are valuable. Generic interpreted loop batching failed its stated speed test.
Three small proofs favored direct data over trees, but did not measure a second interacting host.
The definition's engine contract can accept an implementation that hides execution in decoding.
These findings sharpen the next experiments rather than ending research in those areas.

## What would make the programme distinctive

The prospective contribution is not the invention of continuations, ITrees, abstract interpretation,
or translation validation. It is their connection to a language with Julia's mutable heap,
multiple dispatch, world age, upstream libraries, and observable inference. A publishable result
would need a precise statement, a mechanized bridge, and evidence on programs the authors did not
select for convenience.

Three plausible research papers could emerge:

- A small primitive language whose interpretations connect Base execution, footprints, and
  resource-aware refinement.
- Proof transport for a versioned upstream dynamic-language library, including world and heap
  assumptions.
- An executable semantic laboratory with checked replay and schedule reduction, where failures
  become small replayable witnesses.

None needs a new native code generator first. Native JITs, a wholesale runtime-tree representation,
general multi-language linking, guest-visible continuations, and a browser/GPU platform remain
conditional horizons. Their re-entry conditions are recorded in the dossiers.

## How to use this packet

Select at most two experiments at once under a four-vCPU budget. Freeze inputs before starting,
keep unfavorable results, and stop at each experiment's stated boundary. Promote a result to the
existing RFC register or an issue only after it has survived statement review and an independent
counterexample attempt. This turn does not approve those future implementation changes.

The initial synthesis changed no Rattle, AnTT, Julia, or production source and reran no benchmark
or proof for its research conclusions; its source inspection and document checks are recorded in
[sources.md](sources.md). The [follow-up](labs/README.md) adds small AnTT and TypeScript research
artifacts, with capped warm-cache checks. Production source remains unchanged.
