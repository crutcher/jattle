# X2: twelve actual primitive rows

**Updated result:** a later bounded pass added a checked first-order fragment selector and source-linked
comparison/copy footprint witnesses. See [the design and completion gates](design.md) for the exact
claims, limitations, three semantic rejection controls, and reproduction commands. This is still
short of a general primitive language or X2's execution/proof-saving gate.

The source-inspection pass documented below froze the sample and four requirements for a second
interpretation. It produced no executable translation or new theorem at that stage.

[sample.json](sample.json) fixes twelve actual selectors from `crutcher/verne`, `rfc02/trunk` at
`a4f55d521435ec4a9c645ab980f81168913c354d`. Each source reference records its exact line, anchor,
and complete-file SHA-256. The sample was selected deliberately to cover varied behavior; it is
not random and cannot estimate coverage of the primitive table. Forty-three anchors in twelve
source files were checked against that Git object. Paths below are relative to
`docs/frontier/rfc02/definition/src/` at that revision.

The existing table already supplies descriptive touch letters, and `Verbs.antt` already has both
`perform` and `touches` interpretations over higher-order `Do`. Merely attaching effect labels
to a new syntax would repeat existing work. A useful increment must make the syntax genuinely
first-order, preserve the actual rows' dependencies and exits, and connect its second
interpretation to the old one.

## What the earlier Q14 experiment establishes

`register/questions.md:30` reports an eleven-construct first-order model, a generic proof over it,
and twelve random paper translations: four fitted unchanged, all twelve fitted after six additions.
It leaves a forty-row sample as the next step. The underlying eleven-construct source and twelve
translations were not located in the pinned tracked tree or the sibling sources searched. Treat
that result as **reported design evidence**, not an artifact independently reproduced here.

`TenRows.antt` is a different, available artifact. It proves equations for actual primitive rows,
including arithmetic, ordinary cell-backed memory, constant declarations, throws, and clock
requests. Its opening comment excludes several cases: wrong types/counts, atomic elements,
windows onto another object's bytes, empty memories, and existing constants. It therefore gives
good source-linked bridge targets, but is neither Q14's grammar nor a proof of arbitrary rows.

## Frozen sample and grammar obligations

The “requirement” column describes what a first-order translation must account for. It is not a
claim that a proposed grammar has already represented the row.

| ID | Actual selector | Covered behavior | Requirement or obstruction |
|---|---|---|---|
| P01 | `intrinsic N.add_int` | Scalar arithmetic and definition reads | `two_values` reads definitions, checks matching primitive types, then dispatches through `Bits.two`. Even a successful arithmetic row is not simply a state-free lambda. Width and invalid-argument paths must remain explicit. |
| P02 | `intrinsic N.udiv_int` | Scalar result versus Julia throw | `fits_quotient` guards zero, and `DIVIDE` throws `DivideError`. A natural-number division operator alone gives the wrong exceptional behavior. A narrow unsigned-bit entry can be staged, with its admitted types stated. |
| P03 | `builtin N.memoryrefget` | Aliased read, undefined cell, missing cell | `element_of` may resolve the input reference through a Window into another object. `loaded` distinguishes an uninitialized existing cell (`UndefRefError`) from a nonexistent cell (undefined-behavior stop). A one-level optional value loses this distinction. |
| P04 | `builtin N.memoryrefset` | Aliased write, subtype uncertainty, type error | The row checks orders, resolves the destination, consults `Judge.sub`, and may take the pointer-writing path. Writes belong to the resolved object/cell, not necessarily the input Memory object's name. An opaque `resolve-and-write` node would hide the hardest obligation. |
| P05 | `builtin N.memorynew` | Allocation and rejected size | Size/layout checks precede `new`. An oversized size calls `complain`, which itself allocates the message string before throwing. This is an argument-failure path, not a physical allocator-failure model. |
| P06 | `builtin N.memoryrefnew` | Bounds and alias-preserving reference formation | The row handles both Memory and MemoryRef inputs and performs wrapping offset arithmetic. Bounds checks remain active regardless of the check flag. Producing a reference must not copy the backing object. |
| P07 | `builtin N.getglobal` | Definition lookup, worlds, mutable bindings | `read_global` distinguishes constants, variable cells, declarations, late constants, missing image entries, and excessive module forwarding. A finite dictionary lookup with one “missing” result is insufficient. |
| P08 | `builtin N.declare_const` | Definition update and conditional observation | A new constant appends a definition event; an existing one may call `egal`, which can inspect referenced string bytes. A blanket “definition write only” summary omits conditional heap reads. |
| P09 | `builtin N.isa` | Judge query and honest refusal | `settle` has holds/fails/unsure cases; unsure stops with `gave_up`. A Boolean subtype instruction silently invents a negative answer. `Judge` is a parameter whose semantics needs a separate interface. |
| P10 | `outside N.jl_hrtime` | Host request and reply validation | The result is `Do Asked`, where `Asked` is `says` or `wonders`. There is no request constructor among `Do`'s eight state verbs. Resumption re-executes the row with a recorded reply, checks request identity, and validates number versus bytes. |
| P11 | `runtime N.jl_genericmemory_copyto` | Loops, overlapping aliases, partial failure | The cell path reads all source cells before writing any destination cell. Writes then validate each destination in turn. Source failure prevents writes, but a later destination failure can preserve earlier writes. The byte path needs layout and pointer semantics. |
| P12 | `builtin N._task` | Allocation failure and task-state mutation | A requested size at least `2^40` throws `OutOfMemoryError`. Below that guard, `task_row` reads parent RNG cells, updates one, allocates a task object, and begins its task record. The guard is a chosen Julia-behavior model, not a physical-memory bound or scheduler-completeness result. |

`Table.antt:1–5` explicitly gives the row body precedence over generated table metadata. This is
why the sample records the actual definitions and helper chain, rather than treating a touch-letter
census as the semantic answer.

## Four requirements exposed by the actual rows

**Preserve distinct exits and their state.** The useful interpretation type needs at least return,
Julia throw, definition refusal/undefined behavior, and host request. `Do` handles the first three;
the host-facing `Asked` layer handles the fourth. A resource checker that rolls back a denied
primitive is another layer and must not erase mutations from a genuine primitive error. The
`metered` rollback law does not make every `Do` failure atomic.

**Resolve aliases before claiming independence.** P03/P04 can cross a Window into a backing object's
cells or bytes. The input object's identity is not a sufficient footprint. A future summary may
conservatively return “unknown reachable memory” when it cannot resolve an alias, or require a
checked entry relation. It must not use an unrestricted interpreter callback hidden in the syntax
to claim a first-order translation.

**Keep order as well as sets.** P11's read-all/write-all order is essential for overlapping copies.
Two programs can have identical read/write sets and different results. A footprint can justify
non-interference only with the corresponding execution/refinement law. It cannot replace that
law. The error state also depends on how far the destination writes progressed.

**Account for effects hidden in helpers and error construction.** P05's `complain` allocates;
P08's equality can read heap data; P01/P02 read definitions even on ordinary successful calls.
Effects cannot be inferred soundly by scanning only the outer row for verb names. Each pure
expression or helper introduced into a grammar needs either a transparent finite definition or
an explicit, justified contract. Arbitrary “compute this host function” expressions would defeat
the point of the experiment.

## The smallest next translation, if X2 is resumed

The most discriminating three-row target is P02, P10, and P11's cell-backed branch. This is a
proposed test boundary, not an implementation delivered here:

- P02: admitted unsigned primitive-bit arguments, definition read, zero test, quotient, and
  `DivideError`. Preserve the exact width/type premises instead of claiming the entire intrinsic.
- P10: the complete no-argument clock row, including absent reply, wrong request, wrong datum,
  and successful numeric reply. Keep `Asked` outside the state-verb language unless an explicit
  layer translation is supplied.
- P11: the admitted cell-copy branch, with explicit loops/buffers and source/destination checks.
  Exclude pointer/byte layout branches at admission, with a named reason, rather than routing
  them to an opaque fallback node.

A small typed register syntax could represent these programs as data. Its execution reading and
may-effect/exit reading would then be compared with the source behavior. A bounded executable
comparison would still not prove the translation sound. The next theorem would relate the
first-order interpreter to `perform` and show its predicted effects cover the source's `touches`,
including helper effects. Do not infer that theorem from both interpretations sharing one new
implementation.

## Deliberate negative controls, specified but not run

These controls are source-derived expectations for a later executable experiment. No result below
is represented as a newly executed check.

| Mutation | Discriminating case | Expected rejection |
|---|---|---|
| Omit the definition read from P02's summary | Successful division of admitted bit values | Source `two_values` uses `definitions`; a trace/summary inclusion check must report the missing dependency. |
| Replace P11's snapshot copy with interleaved read/write | One object `[1,2,3,4]`, copy three cells from offset 0 to offset 1 | Source cell-copy order yields `[1,1,2,3]`; interleaving yields `[1,1,1,1]`. Footprint equality alone must not certify equivalence. |
| Treat all P11 failures as rollback | Source has two initialized cells; destination has only one cell; request two writes | Source reads both, writes the first destination cell, then stops on the missing second cell. A fully restored destination is incorrect for this branch. |
| Merge missing and uninitialized cells in P03 | Compare an existing cell containing `none` with an absent cell | The former raises `UndefRefError`; the latter stops with undefined behavior. |
| Treat error construction as effect-free | P05's valid type with a rejected size | `complain` calls `new_text` before throwing. A summary with no allocation misses an actual verb. |
| Accept a clock reply without validating it | P10 receives an entropy-tagged reply or a byte datum | A mismatched request stops as undefined behavior; matching clock with bytes stops as impossible. Neither returns a fabricated number. |

## Scope and verification record

The required repository guidance was consulted: `docs/SPEC.md`, `AGENTS.md`, `STYLE.md`,
`docs/PITFALLS.md`, the crate/tool indexes, the Verne skill, and the Rattle/AnTT language skills.
The local TypeScript/Bun conventions were checked before choosing a bounded lab rather than a
new production tool. No `.rt`, `.antt`, or TypeScript implementation was written during that initial source-inspection
pass; the later checked fragment is recorded separately in [design.md](design.md).

The source manifest was generated read-only from `git show` at the pinned commit and checked
for twelve unique sample IDs, unique matching anchors, line positions, and SHA-256 source
identities. The computation was pinned to CPU 3. No Bazel, bootstrap, proof checker, benchmark,
corpus, or presubmit ran for the source-inspection pass. Its record contains no warm-cache proof
verdict; the later bounded pass does, in design.md. The initial
anchor check correctly rejected the ambiguous prefix `on_two` (which also matches
`on_two_floats`); the manifest uses the complete declaration prefix with its colon.

This lab sharpens [S3](../../semantics-and-effects.md),
[B3](../../boot-and-library-semantics.md), and
[C3](../../compilers-and-engines.md). It supplies a fixed sample and concrete rejection cases;
the reusable, checked second interpretation remains the work to do.
