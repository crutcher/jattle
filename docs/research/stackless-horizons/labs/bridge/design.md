# X1 design: transport a Base theorem through a checked image relation

**Build the scalar `clamp` bridge first, with a checked relation between the two
actual images and their execution states.** Arithmetic is no longer the main
uncertainty. Dispatch, assignment destinations, static parameters, and return to a
caller are. A useful finished X1 proves that the rich definition executes the
existing exported method, using the existing proof of that method. It does not
establish that the independent Rattle kernel or a Julia binary implements it.

This is a design, dated 2026-12-25. Interface names below are proposed. The checked
pieces and commands remain in [README.md](README.md). Source references below are
relative to `crutcher/verne@a4f55d521435ec4a9c645ab980f81168913c354d`, under
`docs/frontier/rfc02/`; the [manifest](sources.json) pins all extracted files.

## New evidence: equal SSA arrays would be the wrong relation

[Assignment.antt](src/Assignment.antt) adds four accepted declarations using the
actual source operations. `Kernel.into (some slot)` updates both the slot and the
current SSA cell. `definition/Step.put_value` updates only the slot when the
current statement is `assign`.

The checked small-image row is **body 196, PC 5**, the `clamp` call to
`promote_type`, with destination slot 5. The local write witness confirms that
`Kernel.wrote` also fills SSA 5. The rich theorem proves that `put_value` at an
`assign` leaves the entire SSA array unchanged. The small witness frame is not
claimed reachable from `start`; these are facts about the actual update functions
and actual source row, not a complete execution counterexample.

Inspection of body 196 finds later reads of slot 5 and no reads of SSA 5. A
pointwise equality of every SSA cell would still fail. The preferred bridge
therefore relates the cells that the remaining program can read and carries a
checked account of how that read set evolves. It must not discard a cell merely
because one tested execution did not use it.

An alternative translation could split a slot assignment into an SSA-producing
evaluation and a slot store. That changes PCs, step counts, pause points, and any
fuel observations. It would require an explicit PC map and a resource/profile
correspondence. Do not adopt that expansion just to avoid the read-set proof.

The [check log](results/assignment.log) records four admissions, no holes or
rejections, with warm imported caches, CPU 1, a 25-second timeout, and the existing
3 GiB virtual-address cap. No other proof corpus was checked in this design pass.

## Four interfaces, each with a separate obligation

Keep source identity, representation, image meaning, and execution separate.
Putting all four into an opaque `Bridge` premise would merely rename the problem.

| Proposed interface | Data or evidence carried | Required check |
|---|---|---|
| `SourceManifest` | Commits, blob IDs, exporter/profile identity, Julia source identity when available | Files match their declared blobs. This is provenance checking, not a semantics theorem. |
| `ScalarNames` | Finite maps from small type/function/primitive IDs to rich types and values | Known names have the required declaration, layout, and calling behavior. Unmapped names are refused. |
| `BodyCertificate` | Source body ID, target method/body, instruction correspondence, reads, writes, static parameters, PC relation | Inspect both actual bodies; every supported source row has the stated target row or finite target segment. |
| `DispatchCertificate` | Fixed image, world, concrete call families, selected events and static parameters | Small `chosen` and rich `Choice.ours.choose` agree under the value/type relation on those families. |

The certificate checker can be a small total AnTT definition over finite data.
Its soundness theorem should yield named local facts, not run the whole method
and compare its answer. Initially it is also acceptable to build the same record
of facts directly with checked proofs. Automation should follow two working
certificates, not precede the first.

### Values and images

Start with an inductive `ValueRelated names small rich`, with only constructors
needed by the call closure:

- `int 0 n` relates to `bits Known.Int64 n`, with `n < 2^64` for valid inputs.
- `bool b` relates to `Rows.bool b`; `ty 0` relates to `typ Known.Int64`.
- `nothing` relates to `Rows.unit`.
- Each used `fn id` relates to one declared rich function value, usually an
  immutable `struct` with its checked function type and fields.
- `prim slt_int` relates to a rich intrinsic value for which the actual
  `Intrinsics.intrinsic_of` returns `slt_int`. Do not guess the encoded number.

The first scalar fragment need not invent an encoding for heap references,
floats, strange values, unions, or arbitrary structs. Its supported-value
predicate and closure proof must show that execution never needs them. A later
heap relation will need alias preservation; it cannot reuse a scalar-only map.

`ScalarNames` must distinguish the namespaces: small Int64 ID 0 and rich
`Known.Int64 = named 16 empty` denote corresponding types, not equal numbers.
Likewise, small function 211 is not rich declaration 211 by convention. Type-valued
arguments also have different dispatch treatment: the small key uses `4096 + t`,
whereas the rich code uses `looked_up`. Prove that connection for the reached
argument families.

Use a frozen rich image and one explicit world first. Its method events must
contain actual bodies, not generators. The current `LengthImage` proves that the
Int64 width premise is inhabited, but it is not the required clamp image. A new
small rich export of the method closure is still needed. Matching that export to
the small pinned image and matching either export to Julia source are separate
claims. A theorem about their agreement does not certify the exporter itself.

### Dispatch without an oracle hidden in a premise

For each reached call family, the certificate should establish these local facts:

1. `Kernel.chosen image (keys_of image args)` returns the declared small entry.
2. Relating the arguments fixes their rich lookup types for every valid bit
   pattern. The proof must not enumerate a few numerical inputs.
3. `Choice.ours.choose defs world lookup_types` returns `runs event statics`.
4. That event is `adds method`, its body is present, and the bodies/static values
   satisfy their certificates. `Calls.tidied` preserves the intended static
   values, and the callable is not diverted through an unrelated builtin row.

The generic statement may be parameterized by a `Judge`; the concrete gate must
instantiate the actual `Choice.ours`, or a separately proved equivalent judge.
A judge written to return the expected row would establish only a conditional
adapter theorem. Mutation of the world, addition of a more specific method, or a
wrong static parameter must invalidate the certificate or change its result.

### Frames, read masks, and pending calls

Propose `FrameRelated certificate phase small_frame rich_frame`. It records the
body/PC correspondence, related static parameters, valid array lengths, and
related slots and SSA values at a checked set of readable indices. It also fixes
the rich frame's world, empty handlers, and `afterwards = none` for this fragment.
Other metadata must be explained by the certificate; do not pretend the small
frame stores source locations or the rich `called` field.

The mask is justified by code, not a chosen trace. For each possible successor,
prove that every operand it reads is related, and that its writes establish the
successor's mask. Calls include their arguments, static values, and destination
on return. A cell that can become live must be established by a related write
before its first read. For `clamp`, the certificate should explicitly show that
SSA 5 is absent from future required reads after its slot-assignment row. A
mutation adding `ssa 5` to a later operand must be rejected.

Do not strengthen the imported `Clamp_right` statement. Its `Returns` already
quantifies over every small caller stack. The bridge instantiates that theorem on
the stacks with a proved rich counterpart. Arbitrary malformed rich callers are
not thereby supported.

`StateRelated` then identifies the one active task and thread, relates its stack,
and preserves an ambient heap and definitions. It needs phases because rich
`Doing.calling`, `Calls.enters`, and `Step.after` separate call progress differently
from the small kernel. Each phase either performs a matched transition or moves
toward one by a proved finite measure. No unbounded stuttering premise is allowed.
No external requests or asynchronous inputs occur in this first fragment.

## Exact dependency order

| Order | Existing source to reuse | Missing proof |
|---|---|---|
| 1 | `Scalar.rich_perform_comparison`; `Source.actual_int64_declaration` | Intrinsic-value decoding and the small/rich callable classification for the selected image |
| 2 | `Kernel.value/values`, `Lists.at1`, `Step.operand/operands` | Reading related live cells yields related values; all reads have valid indices |
| 3 | `Kernel.into/wrote`, `Step.put_value`, new `Assignment` lemmas | Writes preserve the successor read mask and related slots; assignment SSA difference is accounted for |
| 4 | `Kernel.given/entered`, `Calls.arranged/padded/frame_of` | Correct entry slots, static parameters, zeroed SSA storage, and fixed metadata |
| 5 | `Kernel.chosen`, `Choice.ours`, `Calls.dispatch/entered` | Concrete call-family selection and image/body certificates |
| 6 | `Kernel.exec/step`, `Step.does/after/outcome/settled/move` | Finite local simulation and supported-fragment progress |
| 7 | `Kernel.back`, `Run.Returns`, `Step.left_frame/delivered` | Return to every related suspended caller, including its destination store |
| 8 | `Clamp.clamp_right`, `ClampPaths`, `Fast.fast-right`, `Logic.value_of` | Compose imported correctness with the simulation; do not reprove the arithmetic from examples |

The last row consumes `clamp_right` directly. The paths and `Fast` laws explain its
implementation and support diagnosis; the new proof need not inline them all.

## Smallest real path next

Start with **the actual `convert(Int64, x)` body 58** in `prove-base/antt/src/Image.antt`:

```text
1: atom none (slot 3)
2: ret (ssa 1)
```

Its rich-body certificate maps these to `eval (arg (slot 3))` and
`return (ssa 1)`, preserving PCs. Prove execution for symbolic valid `x`, first
from related entered frames with no caller, then with one related suspended
caller. This exercises operand reading, SSA storage, and return without any
primitive or dispatch complexity. It is a real body translation, not proof that
a newly invented `x -> x` program computes the same answer. The source certificate
must bind both rows, argument count, slot count, and absence of varargs.

Then close the actual scalar call closure in this order:

| Body | What the pinned source does | New obligation |
|---|---|---|
| 123 | `promote_type(T,T)`: returns static parameter 1 | Static-parameter mapping |
| 19 | `<(x,y)`: calls `slt_int`, returns its result | Invoke the existing primitive bridge through actual call decoding |
| 28 | `>(x,y)`: calls `<(y,x)` | Nested method call and return |
| 233 | `promote_type(T,S,U)`: two calls to `promote_type` | Returned type values and repeated nested calls |
| 196 | `clamp`: type promotion, comparisons, three conversion returns | Branching and the PC 5 assignment mask |

These six bodies, including 58, are the inspected candidate closure for the
all-Int64 method. A checked closure certificate must confirm it; the table alone
is not that certificate. Start no task scheduler, heap collector, parser, or Base
initialization work to complete these cases.

## Finish gates and how far this is from complete

Effort bands below are planning judgments, not measured velocity or delivery
promises. A focused session means roughly 2–4 hours of implementation and proof
review by someone familiar with the local AnTT workflow. Bands are incremental.
Dispatch proof cost and the exported rich image are the largest uncertainties.

| Gate | Concrete artifact and acceptance condition | Remaining effort band |
|---|---|---|
| G0: current partial bridge | Actual comparison proof, inhabited width, source identity witnesses, alias boundary, assignment mismatch | Done at the narrow stated scope |
| G1: one real body | Body 58 certificate and symbolic rich execution from entered frames; wrong operand/destination rejected | 1–3 sessions |
| G2: concrete image and entry | Rich export for the six-body closure; name/static/dispatch certificates using `Choice.ours`; wrong world/body rejected | 2–4 sessions, low confidence until one dispatch row checks |
| G3: reusable scalar simulation | Read-mask closure, call phases, all six bodies, finite progress, return into related callers | 2–5 sessions |
| G4: transported clamp | Rich normal-return theorem derived from unchanged `clamp_right`; all three signed branches; certificate mutants rejected | 2–5 sessions, depending on G3 reuse |

Thus a credible first finished scalar transport is approximately **7–17 additional
focused sessions**, conditional on the inspected closure staying small and no
new checker limitation. Re-estimate after G1 and the first G2 dispatch row. Stop
and preserve a minimal blocker if two short iterations cannot reduce a proof
obligation; increasing check limits is not the research outcome.

G4 is “fully built” only for this fixed scalar method/image/world fragment. A
reusable Base theorem transporter also needs robust certificate production,
diagnostics, deliberate source-version changes, and a second unrelated method
whose theorem reuses the infrastructure. Treat that as another research milestone,
not an automatic consequence of G4. Binding it to the independent executable
kernel requires an additional implementation simulation and binary trust account.
Neither is included in the 7–17-session band.

For `reverse!`, first add the real vector/memory type and layout relation, preserve
shared memory names, translate one-based to zero-based element places, and prove
coherent read/write behavior. `Reverse_any` already supplies the subrange and
outside-object frame fact. Its exclusion of distinct wrappers over the same bytes
must remain explicit until a byte-alias model is proved. That stage should be
estimated after one real memory primitive bridges; a scalar success supplies too
little evidence for a responsible whole-memory or whole-Base estimate.

## Mutation and review gates

Keep the current three semantic rejects. Add focused mutations at each new
boundary: swap a function/type mapping; select a method outside the fixed world;
alter a static parameter; change a source operand or return destination; read the
omitted SSA 5; alias two names that the relation treats as distinct. Require the
certificate or its theorem to fail for the intended semantic reason. A source
blob mismatch should fail provenance checking before proof reuse.

Independent review should ask whether a certificate premise assumes the desired
run, whether a read mask hides a reachable observation, whether another image
could inhabit the same names incorrectly, and whether progress can be satisfied
by refusal. Keep the primary theorem small enough to read and the warm-cache
validation bounded. The point of the certificate is to make the remaining trust
and support boundary easier to inspect.
