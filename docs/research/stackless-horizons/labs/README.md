# Bounded follow-up: what the first artifacts establish

Bounded follow-ups, 2026-12-25. This is the executable follow-up to the original research dossier. It uses
small standalone checks and source inspection, with trusted warm caches and at most four vCPUs.
These are local research artifacts, outside the product's Bazel targets. The first two experiments
remain X1 and X3, but their next obligations are now more specific.

**Provisional design pass:** [interfaces, completion gates and scheduling](design.md) separates
small lab results from complete experiments and maintained implementations. The branch's
[provisional status and RFC placement](../PROVISIONAL.md) apply to all artifacts here.

| Experiment | Artifact | What it establishes | What remains |
|---|---|---|---|
| X1, partial real bridge | [Bridge](bridge/README.md) | The actual kernels agree on signed comparison under an inhabited Int64 premise. A new assignment witness exposes different SSA updates. | No whole `clamp` execution theorem has crossed machines. Image identities, dispatch and a read-sensitive frame relation remain. |
| X3, one boundary model | [Admission](admission/README.md) | A packed representation reconstructs two logical frames. Guarded reply acceptance, rejection and post-consumption replay are now checked symbolically. | The model is not the actual Julia engine. Its costs are model operations, not machine time or physical allocation bounds. |
| X2, two source fragments | [Primitive sample and fragments](primitives/README.md) | Twelve pinned rows plus a finite selector for comparison and cell copying. A symbolic comparison footprint and concrete overlap/partial-failure witnesses check against the existing definition. | No compositional row translator or universal copy-footprint theorem; the full memory row includes further resolution and layout checks. |

## X1: arithmetic agreement is a smaller risk; linking is the next risk

`bridge/src/Scalar.antt` uses the actual imported `base.Kernel`, `base.Words`, `julia.Intrinsics`
and `julia.Verbs` definitions. Its result is symbolic in the input bits and state, with a stated
type-declaration premise. `Source.actual_int64_declaration` supplies an inhabitant from a real
imported rich image. This is stronger than comparing two handwritten versions of `clamp`.

The imported original `clamp_right` theorem is still a theorem of the small kernel. The entry and
return-PC witnesses identify its exported body; they do not connect that body to a rich machine
execution. The alias witness likewise concerns the actual small-kernel heap's raw read/write
behavior. It does not certify typed Julia memory references or a simulation into the rich heap.

Three deliberately false claims test signed ordering, an omitted width premise in low-level
`on_two`, and a read through an alias after mutation. Rejection of those claims is evidence about
the named statements, not a general mutation score.

**Next unit:** relate the image's function/type identifiers and the selected `clamp` body, then
establish its entry and one branch path using the comparison lemma. Require explicit matching
progress. Reuse the existing arithmetic theorem. Stop if the proposed relation simply assumes
the execution agreement it is meant to prove. General caller handlers and `reverse!` transport
remain later gates.

## X3: reconstruction needs a language, not only a mathematical decoder

`admission/src/Reconstruction.antt` restricts reconstruction expressions to concrete slot reads
and constants. The physical record is deliberately permuted relative to the logical frames.
The checked equations cover reconstruction, one reply transition, preservation of roots and
worlds, and consumption of the pending reply marker. The design pass adds a symbolic guard and
proves reconstruction across acceptance and rejection, plus identity after consumption. The
ownership token belongs to this model; connecting it to a real host adapter remains open.

The TypeScript experiment executes a closed operation language and counts those operations itself.
It does not accept an engine's unsupported numeric assertion that it used zero work or advanced
one move. Its history-only control records inputs and then replays the reference during diagnostic
decoding: it can satisfy weak behavior checks while failing structural admission. Refusal and
stuttering demonstrate why progress must be separate.

This is a useful distinguishing example, with explicit limits. The TypeScript checker is inspected
and tested code, not extracted from the AnTT proof. The experiment has a fixed two-frame boundary;
it does not establish arbitrary stacks, heap collection, foreign effects or the existing `Engine`
interface. Root preservation here means keeping the modeled root values, not proving the whole
Julia root set complete.

**Next unit:** instantiate the same separation at one boundary of the actual definition, with
its real state relation and admitted reply protocol. Establish which logical fields are observable
before allowing any to disappear. A useful candidate and a replaying decoder should receive
different admission results for stated reasons. Keep host time, bytes and model operation counts
as separate claims.

## X2: three requirements that should shape the grammar now

The source sample changes the design of the proposed second interpretation:

- **Failure does not generally undo effects.** The copy path reads its source before writing its
  destination, but a later destination failure can retain earlier writes. A footprint or weakest-
  precondition interpretation must describe that outcome's resulting state.
- **Logical fields are not physical cells.** Memory references and globals resolve through aliases,
  bindings and worlds. A summary cannot safely identify an effect by the argument's surface tag.
- **A requested host action is a result at this layer.** The inspected outside rows return `Asked`
  data. Treating them as a new effect verb that performs IO immediately would change the layering.

Error construction can itself allocate. The primitive note records this and six proposed semantic
negative controls at the row level. The later fragment lab checks three narrower false claims:
rollback after failure, interleaved overlapping copy, and omitted destination reads. It does not
execute all six full-row controls. Q14's earlier eleven-construct model remains reported evidence:
its artifact was not located in the inspected pinned tree.

**Next unit:** translate one comparison row and one aliasing mutation/error row, with an exact
execution reading and a conservative effect reading. Include partial failure from the start.
Do not widen the grammar until those two interpretations have a connecting statement.

## Checking and scope

Each lab README gives its small reproduction commands and source identity. Use the pinned Rattle
checker and its existing trusted cache. Do not substitute a new source revision silently. The
checks are capped and single-threaded; a timeout is an unresolved check, never a negative proof.
The intentionally false fixtures must fail for their expected semantic reason, not an import,
parse, missing-file or resource error.

The first follow-up's integrated recheck admitted the bridge's 17 declarations, the reconstruction model's
23 declarations and its two positive-fixture declarations through the warm cache. It reproduced
exactly three bridge `TypeMismatch` failures and one dropped-root `TypeMismatch`; these were the
expected negative controls. All ten executable cases matched expectations, the three Bun tests
passed (eight assertions), and the TypeScript model and tests passed a strict type check. The
113 extracted source blobs and all 43 primitive anchors across twelve source files matched their
pinned identities. Cached declarations were admitted on trust, not independently re-elaborated
or kernel-checked in this final run.

`taskset -c 0-3 tools/shell/presubmit.sh --static` passed in 61.1 seconds for that first follow-up.
Local Markdown links and `git diff --check` also passed. The static gate is not a full presubmit
or merge-readiness claim; no Bazel or Julia execution was requested for this follow-up.

The original [source ledger](../sources.md) describes the initial documentation pass. This follow-up
adds narrow proofs and a bounded executable model; it does not retroactively validate the other
research proposals or the product binary. No broad benchmark, compiler rebuild, whole research
corpus or Bazel build is needed for these artifacts.

The provisional design pass rechecked 21 bridge declarations, 24 primitive-fragment declarations
and 30 admission-model declarations, plus the two positive root-fixture declarations. All seven
named false claims failed specifically with `TypeMismatch`. The three Bun tests (ten model cases,
eight assertions) and strict TypeScript check passed. Each AnTT invocation retained the trusted
warm cache and stayed below a 25-second timeout on one CPU; at most four CPUs were used together.
The new declarations' original check logs and precise scope are recorded with their labs.
The design pass's static check passed in 64.4 seconds; 71 local Markdown links/anchors and the
staged whitespace check also passed. This remains a static result, not the full merge gate.
