# Int64 arithmetic for a compiled path

Build the library and check its contracts from the repository root.

```sh
nice -n 19 bazel build --jobs=1 //docs/frontier/rfc02/emit/word:word
```

[The functions](src/lib.rt) agree with the operations in
[BaseNumbers](../../unknown-inputs/src/BaseNumbers.antt). A `u64` carries
the bits of an Int64. Comparison uses signed order. Subtraction and
negation wrap, so `magnitude` leaves the bits of `typemin(Int64)` intact.
The trailing-zero count of zero is 64. Both shifts need a count below 64,
and `right` also needs a nonnegative operand.

These contracts cover arithmetic. The caller must check guards, count
interpreter moves and restore the frame.
