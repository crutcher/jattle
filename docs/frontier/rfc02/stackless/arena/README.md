# Main-task objects

An object made by the main task has the name `made (start 0) i`. The index
`i` starts at zero and advances once per object. `Heap` stores objects in that
order in a vector. Each object holds a vector of cells. The name and cell
number are the two indices for a read or write. Neither lookup walks the
previous objects. The vectors hold the types from
[transcribe](../../transcribe/README.md).

Start with `Heap::new()` and `Space::boot()`. Call `make` with the type,
number of simulated bytes and cells. Keep the returned index. Use `read` to
borrow a cell, `load` to copy its value and `put_cell` to replace one cell.
A load can also throw for an uninitialized cell or stop at a missing cell.
Allocation reserves the definition's header and rounds the size up to 16
bytes. An object can still have a name when there is no address for it.

For Int64 fields, `new_int` makes a one-field object, `read_int` accepts
only an initialized Int64 that fits a word and `write_int` checks bounds
before updating. A failed write leaves the heap alone. For Memory,
`memory::memory_type()` returns the type of a non-atomic Memory{Int64}.
`new_memory` allocates the given type with zeroed Int64 cells. It refuses
lengths past a caller-supplied element limit or the address width check.

For the Julia operations on these elements, see [elements](elements/README.md).

## What the map means

In [specs/Lib.antt](specs/Lib.antt), `materialize p xs` keeps the image and
boot task in `p` and pairs the elements of `xs` with their names after it.
Every name in `p` must be a `start`. No other order check on `p` is needed.
`boot_prefix` and `at_boot` connect that split to `Run.booted`. `from_heap`,
`written` and `appended` relate the two vector operations and append to the
definition's `Maps.get` and `Maps.put`. The contracts of `load`, `put_cell`
and `make` use `Verbs.perform` on the resulting state. The map exists in
the proof. The runtime stores no second copy.

This library covers the main task's new objects only. It cannot modify
the image prefix or start another task. The caller checks Julia's type,
layout, field, index and ordering rules before using these storage
operations. The limit on elements does not reserve physical memory. A
copy or overwrite can cost more for a large value.

## Checks and timings

From the repository root run

```sh
nice -n 19 bazel test --jobs=2 //docs/frontier/rfc02/stackless/arena/...
nice -n 19 bazel run --jobs=2 //docs/frontier/rfc02/stackless/arena/bench:arena_bench
```

The tests cover address gaps, stretch rollover, invalid indices,
uninitialized cells, separate objects and arrays. The benchmark uses
[bench](../../../../../crates/rattle/bench/README.md). Both heaps load the
same last Int64 at two sizes. `read` only borrows a cell. `read_int` also
checks its type and extracts the bits. The last timing includes creating
and dropping 1,024 single-cell objects. Its name gives the inline byte
sizes of an object, a cell, a map entry, the heap and its address state.
Those sizes exclude spare capacity and allocations behind the values.
