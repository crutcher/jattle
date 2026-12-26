# A stackless interpreter for runtime images

The same executable reads a new program on every invocation. Each Julia
call pushes a frame on a vector. A refusal leaves the state at the last
completed move. The input is a [compact image](FORMAT.md) with a small set of Julia
types and instructions. A separate importer reads the notation emitted
by [export.jl](../definition/tools/export.jl).

## Try it

Use the repository toolchain on x86-64 Linux. From this directory run

```sh
nice -n 19 bazel test --jobs=2 //docs/frontier/rfc02/stackless/...
demo=../../../../bazel-bin/docs/frontier/rfc02/stackless/demo/demo
p=../unknown-inputs/src/ProgramsImage.antt
nice -n 19 bun lower.ts "$p" gcds 12 18 | nice -n 19 "$demo" 10000
nice -n 19 bun lower.ts "$p" sref 50    | nice -n 19 "$demo" 10000
nice -n 19 bun lower.ts "$p" t012       | nice -n 19 "$demo" 10000
nice -n 19 bun check.ts --no-build
```

The number after the executable is the move budget. Look for `over` and
results 6, 1275 and 7. The last example fills a vector and reads its
second element. Try a budget of 8 or the out-of-bounds example `t016`.
The reply gives completed moves, stack depth, zero-based method index,
one-based statement number, an Int64 or unit result when available,
nanoseconds decoding and nanoseconds running. A final return keeps the
last frame. The times exclude reading stdin and printing the reply.

`check.ts` compares loaded calls with a fresh Julia 1.14.0-rc1 process.
Set `JULIA` to its executable if necessary. To try another program,
use the exporter's `--batch` convention with a nullary test function.
The exported methods depend on which branches the exporter observed.
For instance, with a writable scratch directory in `EVAL_WORK` run

```sh
nice -n 19 "$JULIA" -O1 --startup-file=no --threads=1 ../definition/tools/export.jl --batch depth.jl "$EVAL_WORK"
nice -n 19 bun lower.ts "$EVAL_WORK/DepthImage.antt" down 10 | nice -n 19 "$demo" 1000
```

The command line accepts a Main function name and signed Int64 arguments.
A missing name is an importer error. A function without a supported
specialization, or with the wrong arguments, can refuse before move one.

## What the theorem says

[decoded](checkpoint/specs/Lib.antt) partitions the bytes and interprets
the rows. It builds the image and calls the definition's `booted` on its
entry and arguments. [unpack and execute](checkpoint/src/lib.rt) check
against that function. The decoder is part of the proof. A successful
`execute` returns the state and a [Report](basis/src/Prefix.antt) from
the decoded start. [The driver](demo/specs/Lib.antt) also ties its output
line to the input file and the report. File I/O and the clock are host
operations.

The contract of [run](src/lib.rt) is unchanged. After n completed moves
the result is exactly the definition's `run ours` for the first n log
entries, padded by quiet moves on thread zero. The report bounds n by
the budget and justifies the reason for stopping. It gives no guarantee
of progress. The current loop accepts only quiet inputs on thread zero.
A caller may keep the machine and call `run` again with the unused log.
This version replaces the old two-image file checkpoint interface. It
does not serialize a paused machine or read those old checkpoints.

### Which image

[lower.ts](lower.ts) is outside this theorem. Its output is a projection
of an export. It selects exact specializations, substitutes supported
static parameters, resolves some constants and gives each retained
function its own type. For instance, the path through `cconvert`,
`convert`, `Int32` and checked narrowing uses concrete integer and
type arguments. The importer can omit a method, choose a specialization
that Julia would not choose, or change a call into simpler operations.
An unsupported statement keeps a position that refuses. There is no
proof of equivalence to the exported image or to Julia itself.

* [thunks.ts](thunks.ts) reads top-level CodeInfo from the initial heap.
  A literal `jl_eval_thunk` becomes a call of a new nullary function.
  Its first instruction switches to the latest world. Slot and branch
  numbers change to accommodate self and this instruction. The definition
  reads CodeInfo at call time. Here the code is frozen at import.
* [objects.ts](objects.ts) projects Ref and one single-field mutable
  Int64 record onto a box. It expands literal vectors, indexing and
  selected property and length operations into Julia object and memory
  rows. This assumes the ordinary Base operations. It erases the Vector
  wrapper and uses non-atomic Memory of Int64. The resulting move counts
  describe this compact code.
* The initial heap has no user objects. The compact image omits most
  type and module metadata. It does not implement general overloaded
  dispatch, exception unwinding, arbitrary foreign calls or Julia I/O.

### Method choice, names and objects

[Compact](basis/src/Compact.antt) supplies the declarations used here.
The loader fills the method vector in event order. Function i has a
distinct ordinary head, and method i has precisely its argument tuple.
[Select](basis/src/Select.antt) shows that other heads are skipped, the
selected tuple fits and the definition's choice is unique. The result
holds at every world from boot, including after fresh binding events.
[choose](src/choose.rt) checks the index, profile and world at run time.
[Dispatch](basis/src/Dispatch.antt) connects selection to Julia's call
and the frame that it pushes. No method numbers come from the executable.

Each constant has an empty name in its own numbered module. New bindings
use one-byte names in module 2. [Binding](basis/src/Binding.antt) handles
fresh declarations, lookup of the declared type and Int64 reads and writes
at the latest world. Repeated declarations refuse. A handler saves its
own world. The loop supports entry and leaving one handler.

[primitive](src/primitive.rt) takes the row with its operand locations,
the frame, and the mutable table that owns the heap. Scalar rows and
[object rows](src/objects.rt) share this entry. A new row must establish
the same result and state as evaluation of that expression, or leave the
table unchanged on refusal. The [arena](arena/README.md) uses transcribed
objects. The runtime indexes them by allocation number. Its model appends
their ordered reference and object pairs after the boot prefix.
[Objects](basis/src/Objects.antt) includes the write and the subsequent
frame update in one Julia move. A single allocation of Memory is limited
to 1,048,576 cells. An invalid index refuses before the access.

## Count and measure

```sh
nice -n 19 bun count.ts
nice -n 19 bun count.ts --no-build --each
nice -n 19 bun count.ts --no-build --no-lift
nice -n 19 bun bench.ts --no-build
nice -n 19 bazel run --jobs=2 //docs/frontier/rfc02/stackless/arena/bench:arena_bench
nice -n 19 ../../../../tools/shell/probe.sh nice -n 19 bun bench.ts --rss "$EVAL_WORK/DepthImage.antt"
```

Set `YARDSTICK` to the corrected images directory and `MOVES` to override
the default 10,000 moves per image. The script runs every exported
`t001` in a separate process. It also checks a shorter prefix at each of
the two known wrapper shapes. The first foreign call is at PC 7 or 8.
After 44 or 45 moves, the call and the world update take two more moves.
The shorter run must spend its budget and reach a lifted frame at depth
two and PC 2. The difference in move counts tells us how many more moves
the longer run made, even if it later pushed a frame or returned to the
wrapper. A difference of one means no second move followed within budget.
The script groups first lowered instructions by global read, global
declaration or other. They can include compiler bookkeeping. This cannot
establish how many user-written statements ran. Use `--no-lift` to leave
the foreign call unsupported.

`--each` prints the stop and instruction for each image. The ten largest
groups use the call head or read at the first refusal. The omitted count
within each group is how often the importer emitted a stop. Even for an
encoded call a missing method or unsupported argument may block it.
These counts cannot predict how many programs would finish after a change.

An ending matches only for a normal unit return with both expected Julia
streams empty. The supported operations emit no Julia bytes. Expected
answers are consulted only after a run ends. If no runs finish, the
ending comparison is untested.

`bench.ts` gives medians of nine processes for the sum with a local, a
Ref and a field. Absolute timings varied by more than a third on repeat
runs. Compare the two heap layouts at both sizes in the same run to see
how load time changes as the heap grows. The optional memory test uses
the depth image exported above. It reports median peak resident KiB from
three processes per size for recursion and for a single allocation. Use
the probe for depth and memory tests.
