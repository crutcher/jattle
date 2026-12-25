# X1: a checked primitive bridge for the existing clamp proof

**Result, 2026-12-25:** 17 declarations accepted; three deliberately false claims
rejected with `TypeMismatch`. The useful new theorem executes the rich definition's
actual signed-comparison primitive and connects its answer to the primitive used
by the existing `clamp` proof. This is a partial bridge. No theorem here says that
the rich definition executes the complete `clamp` body correctly.

The [build design](design.md) specifies the next image/body/dispatch certificates,
proof dependencies, finish gates, and effort bands. A subsequent bounded check
added four declarations in [Assignment.antt](src/Assignment.antt): the small
kernel writes an assigned result into both slot and SSA storage, while a rich
`assign` writes only the slot. This rules out a naive all-SSA-cells frame relation;
the [additional log](results/assignment.log) is separate from the original
17-declaration result below. It is not full method transport.

The bounded experiment stopped after the primitive proof and source witnesses.
It did not implement another clamp, introduce an interpreter-agreement premise,
change upstream source, or run Julia, a build, a benchmark, or the Base proof corpus.

## What was checked

[Scalar.antt](src/Scalar.antt) proves, for every rich state `s`, maker `me`, and
natural numbers `a, b`:

```text
bits_of s.defs Known.Int64 = some 64
  implies
perform me (two_values slt_int (bits Known.Int64 a) (bits Known.Int64 b)) s
  = (got (Rows.bool (base.Words.slt 64 a b)), s)
```

`perform`, `two_values`, `bits_of`, and `Rows.bool` are imported from the pinned
rich definition. `base.Words.slt` and `Small.do_prim` are imported from the pinned
proof kernel. The companion lemmas establish the common signed-order rotation,
the small kernel's result, and the rich `on_two` operation. Heap, tasks,
definitions, and every other component of `s` are preserved by the equation.
The theorem has no bound on these bit-pattern naturals because the two source
operations compute the same expression for all naturals. **Julia `Int64` inputs
still require `a,b < 2^64`; the original clamp theorem requires that bound on all
three inputs.** No claim that arbitrary naturals are valid Julia values is added.

[Source.antt](src/Source.antt) imports `base.Clamp.clamp_right` at its original
`Clamp_right` type. Its statement returns `high`, `low`, or `x` under the existing
signed-order premises, for every suspended small-kernel caller stack. We have not
weakened it to a few examples. Its proof and imported dependencies were reused
through the warm cache; this is not a fresh check of that proof corpus.

Source witnesses additionally check the actual small-image dispatch entry and
three return rows. `actual_int64_declaration` checks the width premise against
the existing rich `LengthImage.image`, so the premise is inhabited by a supplied
image. That image is a width witness; it is not a rich export of this clamp body.

| Source fact | Exact correspondence |
|---|---|
| `Statements.i64` | `base.Kernel.int 0`; small image type 0 is `Int64` |
| Rich scalar encoding | `bits Known.Int64 n`; `Known.Int64 = named 16 empty` |
| Boolean result | Small `bool b`; rich `Rows.bool b = bits Known.Bool (if b then 1 else 0)` |
| `Image.clamp_fn` | `fn 211`; argument lookup key `[211,0,0,0]` selects body 196 |
| Body 196 | The exported `clamp` body, marked `intfuncs.jl:1469`; 20 statements, five slots |
| Return rows | PCs 11, 17, 20 return SSA values 10, 16, 19 |
| Existing path lemmas | `ClampPaths.from_1/from_2/from_3`: 29/35/35 small-kernel moves |

These are facts about the pinned exported image. The source-location comment is
provenance supplied by that image, not a newly checked Julia source-to-image theorem.

## Where complete transport still stops

The scalar arithmetic is compatible, but matching numeric IDs alone is false:
small type 0 and rich declaration 16 belong to different namespaces. Likewise,
small `fn 211` is not automatically a rich callable of declaration 211.

The next bounded obligation is a translation certificate for body 196 and its
actual call closure. Its source calls `promote_type` (function 70), `>` (115),
`<` (136), and `convert` (66). A successful bridge must:

1. Relate those functions, types, static parameters, and immutable values to a
   particular rich image; connect small table lookup to rich method selection in
   a stated world. Check the certificate against the exported rows.
2. Translate the actual statements, preserving destinations and program counters.
   Relate small `Frame.sps` to rich `Frame.statics`, and explain extra metadata.
3. Prove the corresponding rich steps simulate the small steps on that closure,
   including return-value stores into suspended callers. Prove progress on this
   supported normal-return fragment, rather than only conditional correctness.
4. Compose that simulation with the existing `clamp_right`. Do not replace its
   method calls with an independently written arithmetic clamp.

Exceptions, live handlers, allocation, dynamic method updates, and the independent
Rattle binary remain outside this lab. No obstruction to the complete theorem was
proved. The missing-width control does exhibit a concrete failure of a proposed
low-level `on_two` bridge that omits the image-declaration condition. It is not
a test of the full `two_values` guard's behavior when a declaration is absent.

## The reverse! alias boundary

[Aliases.antt](src/Aliases.antt) is a raw small-kernel heap alias witness using the
actual `base.Heap.write` and `Heap.reading`. After changing cell 1 of memory 1 from
7 to 9, two `item` values with different type tags but the same memory name both
read 9. This operation ignores those type tags and ordering symbols; the lab does
not prove that tags 40 and 41 are admissible Julia `MemoryRef` types. It establishes
neither execution of `reverse!` nor correspondence with rich-definition values.

The inspected `MemStatements.Reverse_any` already supports vectors viewing a
subrange `before ++ xs ++ behind`, and promises that the memory becomes
`before ++ reverse xs ++ behind`. Other heap objects remain structurally unchanged.
That does **not** mean another vector's visible elements remain unchanged: its
unchanged fields can still reference the modified memory. A representation relation
must preserve the shared memory name and index, including the shift from small
one-based memory places to rich zero-based `item` indices.

The existing theorem explicitly excludes two distinct Memory wrappers over the
same bytes (`unsafe_wrap`). The small heap has no way to express their byte alias.
Transporting it to richer memory must either prove a coherent byte/cell relation
that updates all overlapping views, or retain that explicit subset. A per-object
frame rule cannot silently be extended to “all other wrappers observe no change.”

## Reject controls and limits

| Control | False claim | Observed rejection |
|---|---|---|
| `UnsignedComparison` | The word for signed −1 is not less than 0 | `TypeMismatch`: `true` versus `false` |
| `MissingWidth` | Low-level `on_two` without an Int64 declaration has the expected signed comparison | `TypeMismatch`: Boolean bits 0 versus 1 |
| `PrivateAlias` | A second reference to the modified memory still sees 7 | `TypeMismatch`: 9 versus 7 |

All three errors are semantic mismatches, not missing imports, syntax errors,
timeouts, or open holes. The reject project is separate from accepted `src/`.
[Accepted log](results/accepted.log) and [reject log](results/rejected.log) preserve
the checker output. Accepted exit status was 0; reject status was 1.

Every check used CPU 1, a 25-second timeout, and the default warm cache. The final
accepted run trusts already cached declarations, including the lab's prior check;
the first check of `Scalar` admitted all six of its declarations. Native `nat`,
`char`, and `string` extensions were enabled. No cold-check claim is made.

The virtual-address cap was 3 GiB. This is not an RSS measurement or bound on a
future Verne runtime. A 1 GiB virtual cap failed before elaboration because AnTT
reserves a 1 GiB working stack plus allocator address space. The cap was adjusted
for startup; the 25-second timeout and one-CPU affinity were kept.

## Reproduce this narrow check

Use the existing checker; do not bootstrap it. The checked toolchain was
`anthropics/rattle@3237c1496bb7566637d2bacf51c67d8c984d4e56`; its AnTT SHA-256 and
all 113 extracted source blobs are in [sources.json](sources.json). Every extracted
source file was matched to its Git blob at the revision below. There are no changes
to those extracted sources, and no reads from moving sibling worktrees.

From the repository root, materialize the pinned source in the ignored lab area:

```sh
taskset -c 1 mkdir -p docs/research/stackless-horizons/labs/bridge/.work/pinned
taskset -c 1 bash -o pipefail -c 'git archive a4f55d521435ec4a9c645ab980f81168913c354d docs/frontier/rfc02/prove-base/antt/src docs/frontier/rfc02/definition/src | tar -x -C docs/research/stackless-horizons/labs/bridge/.work/pinned'
cd docs/research/stackless-horizons/labs/bridge
```

Generate local project files from the small template. Set `BRIDGE_RATTLE` to the
existing Rattle checkout if it differs from this machine's path:

```sh
BRIDGE_RATTLE=/home/dev/src/crutcher/rattle taskset -c 1 bun -e '
import {readFileSync, writeFileSync} from "node:fs";
import {resolve} from "node:path";
const lab = process.cwd();
const base = resolve(".work/pinned/docs/frontier/rfc02/prove-base/antt");
const julia = resolve(".work/pinned/docs/frontier/rfc02/definition");
const rattle = resolve(process.env.BRIDGE_RATTLE);
const cfg = JSON.parse(readFileSync("project.template.json", "utf8"));
for (const key in cfg.mounts) cfg.mounts[key] = cfg.mounts[key]
  .replace("@RATTLE@", rattle).replace("@BASE@", base).replace("@JULIA@", julia);
const save = (folder, value) => writeFileSync(folder + "/antt-project.json", JSON.stringify(value));
const {base: unusedBase, julia: unusedJulia, ...common} = cfg.mounts;
save(base, {name:"base", mounts:{std:common.std, native:common.native}, "native-extensions":["nat"]});
save(julia, {name:"julia", mounts:common, "native-extensions":cfg["native-extensions"]});
save(lab, cfg);
save(resolve("fixtures"), {...cfg, name:"bridge_reject", mounts:{...cfg.mounts, bridge:lab}});
'
taskset -c 1 timeout 25s prlimit --as=3221225472 -- /home/dev/.local/share/rattle-toolchains/3237c149/antt check src
```

The negative controls must produce exactly the three named `TypeMismatch` errors:

```sh
cd fixtures
taskset -c 1 timeout 25s prlimit --as=3221225472 -- /home/dev/.local/share/rattle-toolchains/3237c149/antt check src
```

Do not treat an arbitrary nonzero exit as passing the negative controls. Read the
error names and kinds. Neither preparation nor these commands clears the cache.
