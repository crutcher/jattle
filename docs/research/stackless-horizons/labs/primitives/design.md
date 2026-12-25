# X2 design: first-order primitive fragments and a second reading

**Current result:** [Fragments.antt](src/Fragments.antt) contains a small, checked source-connected
skeleton. It represents signed comparison and a cell-copy fragment as first-order data, executes
them through the existing `julia.Verbs.perform`, and separately predicts their possible memory
touches. It does not introduce another primitive interpreter.

The checker admitted 24 declarations with no holes. A symbolic comparison-footprint equation has
an inhabited Int64 declaration premise. Two concrete raw-heap executions establish overlapping
copy and partial destination failure, with touch-coverage equations for both. Three deliberate
false claims were rejected for semantic `TypeMismatch`. Dependencies used the requested trusted
warm cache; these checks are not a fresh audit of the imported definitions.

This is a **two-constructor fragment selector**, not the general typed row language or translator
envisaged by Q14. Its usefulness is that execution, aliases, errors, and predicted effects already
meet actual source definitions. The original [twelve-row sample](sample.json) is unchanged.
Signed comparison is an additional control shared with X1, not a thirteenth member silently added
to that frozen sample.

## What was checked, exactly

| Statement | Scope |
|---|---|
| `comparison_touches` | For every maker, state, and two natural-number bit patterns, if the state's actual Int64 declaration has 64 bits, the real `two_values slt_int` touches exactly `knows`. |
| `actual_width` | The actual pinned `LengthImage.image` inhabits that declaration premise. It is not an assertion about every image. |
| `overlapping_copy_reads_before_writing` | The real `read_cells` followed by `write_cells` changes one raw object's cells `[7,9,11]` to `[7,7,9]` when copying two cells from offset 0 to offset 1. |
| `failed_destination_keeps_first_write` | Copying two source cells into a one-cell destination stops with the source's exact undefined-behavior message, after retaining the first write. |
| The two `*_touches_are_covered` equations | The source execution's touches are included in the candidate footprint for those exact two states and fragments. |
| Negative controls | Rollback-on-error, interleaved-copy output, and omitted destination reads each fail for the intended semantic reason. |

`execute` is defined as `perform me (meaning fragment) state`. This is reuse, not a new execution
correctness theorem. `meaning` maps the copy selector to the existing read-all/write-all helper
sequence. The actual `jl_genericmemory_copyto` row additionally performs type/layout checks and
selects cell versus byte paths. No theorem yet says that an arbitrary invocation of that whole row
enters this fragment.

The heap witnesses deliberately exercise raw cell operations. Their object metadata is not an
inhabitant proof for a complete, well-typed Julia image. They establish neither correct Window
resolution nor a MemoryRef admission rule. These exclusions matter: the full row can resolve
aliases through layouts and pointers that the present selector never sees.

`predicted` is a **candidate** footprint on arbitrary inputs. Its comparison guarantee requires
the width premise; without a valid primitive declaration, error construction may allocate.
Universal coverage for copy is unproved. The artifact does not smuggle either restriction into
an unconditional “all rows are safe” claim.

## Minimal language boundary

The checked selector is intentionally too small to serve as the finished grammar. The next useful
grammar should expose the two fragments' control, not add one opaque opcode per row. Keep its
first version to the following forms:

| Component | Proposed minimum |
|---|---|
| Typed values/registers | Natural-number bit patterns, Booleans, object references, cells, optional cells, and finite cell buffers; distinguish missing cell from present-but-uninitialized cell. |
| Pure expressions | Constants, typed register references, bounded arithmetic and comparisons, and finite buffer access with explicit failure behavior. No arbitrary host-function callback. |
| State operations | Read definitions, read a cell, write a cell, and the small admitted queries needed by the selected entry. Introduce allocation only when P05's successful and throwing paths are both represented. |
| Control | Sequencing, case analysis, and bounded iteration with explicit accumulator/register state. A loop's bound belongs to its program semantics, not an unlogged interpreter timeout. |
| Endings | `give value`, `throw JuliaValue`, and `stop reason`, each paired with its resulting state. |
| External interaction | A separate `Asked = says value | wonders request` result at the outside-row layer. Reply identity/type checks precede continuation. |

The first-order requirement concerns **program data**: it must contain no AnTT function-valued
continuations or opaque executable closures. The interpreter that lowers such data to `Do` may
use functions internally. Dependent typing or a checked register typing judgment should ensure
operands and continuation results match. Type correctness alone does not imply alias correctness,
source refinement, termination progress, or resource adequacy.

Keep the grammar fixed while translating the first two bodies. An unsupported helper must produce
a specific grammar gap. It must not become a “run this source function” escape hatch. The current
selector's direct helper calls are acceptable only because it explicitly stops short of claiming
that grammar experiment.

## Exact execution and conservative effects

For the full typed grammar, define execution by a single translation into the pinned `Do`
semantics, then reuse `perform`. The result is `Got Val × State`, preserving the actual state even
on `threw` and `stopped`. A separate host-level transaction may roll back resource denial; that
is not the semantics of an ordinary primitive throw or failed cell write.

The second reading should initially be a conservative may-footprint and exit summary. For a
copy count `n`, it predicts source reads at `source[offset .. offset+n)` and destination reads and
possible writes at `target[at .. at+n)`. Destination reads are necessary because `put_cell`
checks that the old cell exists. Aliasing is equality of the resolved object name and cell index;
different surface references do not establish disjointness.

This reading may overapproximate branches. It must retain dependencies used to resolve a region,
including definitions, object heads, and Window fields. Unknown resolution should produce a
conservative unknown region or refuse an optimization, never manufacture separation. A footprint
contains too little information to prove the copy's output: interleaved and snapshot copying can
touch the same cells. Ordering and values remain obligations of exact execution/refinement.

The main proposed theorem is conditional on an explicit entry relation:

```text
Admitted(source arguments, source state, typed program)
  implies execute(program, related state) matches the source outcome and final state,
          and every actual source touch is covered by summarize(program, entry facts).
```

“Matches” must state its value/heap/name relation and preserve every permitted exit. An entry
relation cannot simply assume source execution equals translated execution. Its facts should be
checkable structural properties: types, layouts, resolved aliases, valid register bindings, and
any selected primitive policy. The comparison width witness is one small example of a premise
that can be inhabited rather than wished into existence.

## Host requests and resources stay separate

P10's clock operation returns `wonders clock` when there is no reply. On resumption the source
row runs again, validates the request, and converts the reply to `says`. A mismatched request and
a byte datum in place of a number have different stop reasons. No IO occurs inside the fragment
interpreter merely because the syntax contains a request result.

A future host theorem must additionally establish request ownership, single-use physical replies,
callback context, and preservation of already emitted effects. The syntax/footprint theorem does
not establish those protocols. Likewise, verb counts omit potentially expensive pure arithmetic,
layout search, allocation implementation, and destruction. A semantic footprint is not a latency
or physical-space bound; X3 and the bounded-runtime work must state those extra contracts.

## Finish gates and distance to completion

The estimates below are coarse focused engineering-day/session bands for one person with the
current toolchain working. They are planning judgments, not forecasts or promises. Dependencies
overlap X1/X3 and must not be added mechanically to their estimates.

| Level | Remaining work and exit gate | Rough effort |
|---|---|---|
| Next convincing research slice | Expand the two selectors into a fixed typed instruction grammar; express comparison and the cell-copy body without opaque helper opcodes; prove generic touch coverage for the copy loop and one source-to-grammar equation under an inhabited entry relation. Run the three existing controls plus missing-source-cell and invalid-width cases. | 2–5 focused days, or roughly 4–10 short sessions; may stop earlier on a grammar obstruction. |
| Original full X2 research gate | Reuse the frozen twelve-row sample: translate or explicitly account for every row, including awkward cases, before extending syntax or selecting more rows. Cover allocation and allocating errors, definition updates, judge refusal, and one host-request row. Validate source-to-grammar connection and a genuinely reusable second interpretation across varied rows. Record representation size and proof effort; reject escapes that merely embed the old interpreter. | Approximately 2–4 focused weeks if the language remains small; longer or infeasible if layouts/judges require redesign. |
| Maintained production implementation | Choose an owner and stable syntax/version policy; integrate row generation/checking, diagnostics, regression tests, source updates, execution backend, host boundaries, and resource contracts into the product. Preserve Julia fidelity and prove the actual runtime path. | At least several additional engineer-weeks, plausibly months; too uncertain for a useful narrow estimate before the research gate. |

The immediate blockers are concrete. Q14's reported grammar artifact has not been located, so it
cannot yet be reused or compared line by line. Full copy admission needs the real layout and alias
relation. Judge operations require contracts for uncertainty and definition growth. Allocating
errors prevent simplistic effect-free failure rules. The library/image bridge is still partial,
and no ordinary source-to-binary claim follows from this lab.

Stop the grammar experiment if the second interpretation cannot reject a bad optimization, if
most rows need opaque helper calls, or if the entry relation restates the desired execution
agreement. A smaller admitted language with explicit refusal is useful; a broad vocabulary whose
meaning lives in unchecked callbacks is not evidence for X2.

## Reproduction and recorded scope

Use the same pinned source extraction and toolchain setup as
[the bridge lab](../bridge/README.md#reproduce-this-narrow-check). After its local project file exists, from this
directory generate the two local mount files; they are ignored because they contain machine paths:

```sh
bun -e 'const fs=require("node:fs"); const p=require("node:path"); const c=JSON.parse(fs.readFileSync("../bridge/antt-project.json","utf8")); delete c.mounts.base; c.name="primitive_fragments"; fs.writeFileSync("antt-project.json",JSON.stringify(c)); fs.writeFileSync("fixtures/antt-project.json",JSON.stringify({...c,name:"primitive_fragment_reject",mounts:{...c.mounts,primitive_fragments:p.resolve(".")}}));'
taskset -c 3 timeout 25s prlimit --as=3221225472 -- /home/dev/.local/share/rattle-toolchains/3237c149/antt check src
```

The positive command must exit 0. From `fixtures/`, run the same bounded checker command on `src`;
it must exit 1 with precisely the three named semantic `TypeMismatch` failures. Parse, import,
memory-limit, or timeout failures do not count as successful negative controls. Recorded outputs
are [accepted.log](results/accepted.log) and [rejected.log](results/rejected.log).

The accepted run checked 24 new declarations; imported dependencies were admitted through the
trusted warm cache. No proof budget was raised. No Bazel, bootstrap, Julia corpus, benchmark,
production source change, or full presubmit was used. The previous sample remains source
inspection; these later checks add only the narrow claims stated above.
