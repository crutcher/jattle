# Int64 elements

These are the direct, non-atomic operations on a Memory{Int64} in the
[main-task heap](../README.md). The caller has already recognized the
value's type, the order `:not_atomic` and a Boolean bounds flag.
The functions accept either bounds flag. They check indices in both
cases.

* `memory_len` reads the count, the Memory's first field.
* `memoryrefnew` takes a one-based index from the start of the Memory
  or from a reference to its first element.
* `offset` starts at a zero-based element and adds the one-based shift
  with Julia's 64-bit wraparound.
* `memoryrefget` returns an Int64 as its bits. `memoryrefset` writes those
  bits. Both take a zero-based index.

The object number is the index given by `Heap::new_memory`. Each
operation first checks for a GenericMemory object. The caller supplies
the Int64 view. An unsupported access returns `None` or `false` and
leaves the heap alone. This includes windows onto another object's
bytes, missing elements and reads of uninitialized cells. There is no
exception path here.

The statements of `Performs`, `Points`, `Reads` and `Writes` in
[specs/Lib.antt](specs/Lib.antt) relate successful calls to the
definition. The result passes through `Calls.value`, so a caller can
use the equality in a Julia move. The statements cover arbitrary
start-only prefixes of the heap, as in `arena`.

From the repository root run

```sh
nice -n 19 bazel test --jobs=2 //docs/frontier/rfc02/stackless/arena/elements:elements_test
```
