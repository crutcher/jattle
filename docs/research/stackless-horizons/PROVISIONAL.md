# Provisional research branch and RFC placement

**Provisional, 2026-12-25.** This branch is a research dossier with small experimental artifacts.
Publishing it makes the work reviewable; it does not adopt its architecture, select the reference
semantics, or declare it ready to merge. These directions may need to be split into new RFCs or
mapped to existing RFCs. The permanent home of the documents is still undecided.

The active branch is `research/stackless-horizons-20261225`. The original source snapshot and
current product baseline are recorded in [sources.md](sources.md). New evidence belongs to the
[bounded labs](labs/README.md), with [design and completion gates](labs/design.md). Existing RFC
titles below name related responsibilities; they do not imply acceptance of our proposals.

## Proposed placement

| Work | First existing home to consult | When a separate RFC would help |
|---|---|---|
| X1: transport a Base proof between machines | RFC 11, program proofs; RFC 04, refinement coverage; [#2239](https://github.com/crutcher/verne/issues/2239), semantic bridges; [#2241](https://github.com/crutcher/verne/issues/2241), whose lowered Base | If versioned image certificates and library-proof transport acquire an independently reusable interface and maintenance policy |
| X2: a first-order primitive language with execution and effect interpretations | RFC 02's primitive definition, RFC 09's outside boundary, RFC 11's proof consumers; RFC 13 compiler-stage work is an adjacent consumer | If the same finite syntax and sound interpretation laws serve at least two real consumers. A new primitive-language RFC should state grammar, outcomes, trust boundary and migration, rather than fold all of this into the frame-machine RFC |
| X3: structural reconstruction, progress and resource admission | RFC 10, engine representations; RFC 02, frames and request/resume; RFC 03, roots/heap; RFC 12, limits/profiles | If admission becomes a shared contract for optimized engines, debugging and collection, independently of one layout or compiler pass |
| ITree and categorical laws | RFC 02's effect boundary and RFC 11's proof interface | Revisit after X4 supplies a second host/client. These labs do not settle the runtime representation or justify a general categorical framework |

RFC 01's outcome distinctions and RFC 08's observation classes constrain all three experiments.
The [coverage map](coverage.md#adjacent-rfc-0113) and its pinned sources explain these connections.
Do not allocate RFC numbers in this packet or silently rewrite an existing accepted decision.

## What publication means

The maintainer requested pushing this provisional branch. The current scope is the dossier,
bounded labs and their design notes. It changes no production interpreter or upstream Rattle.
The lab checks are warm-cache research checks; the repository's static check is not the full
merge gate. A future landing should select one coherent slice, name its issue and RFC home,
review its assumptions, and run that slice's applicable checks on its landing revision.

The live issue bodies were consulted on 2026-12-25. [RFC 02's issue](https://github.com/crutcher/verne/issues/921)
keeps both existing evaluators and semantic depth, while [#2239](https://github.com/crutcher/verne/issues/2239)
leaves the research definition beside the shipping machine. X1's present bridge is between the
small Base-proof kernel and the rich research definition. It is **not** a completed row of the
shipping machine's 100-row bridge in #2239. Preserve that distinction when assigning follow-up work.
