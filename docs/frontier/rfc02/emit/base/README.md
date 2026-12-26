# Jumping into the binary gcd loop

From the parent folder run

```sh
nice -n 19 bun emit.ts
nice -n 19 bazel test --jobs=2 //docs/frontier/rfc02/emit/base:base_jump_test
```

[The generator](../tools/binary.ts) reads the lowered methods for
`Base.gcd(::Int64, ::Int64)` and its helper `_gcd` in
[BaseImage](../../unknown-inputs/src/BaseImage.antt), events 330 and 333.
The symbolic evaluator comes from [base-compiled](../../base-compiled).
It finds the back edge, reads the test and computes expressions for
the live outputs of entry, round and exit. The generated decoder binds
shared terms once and uses [checked word operations](../word).
It generates [proofs](proofs/Row.antt) that rewrite those bindings
in reverse order and apply the path lemmas.

The frame layout, live names, guards and cut points are specific to
this method. [Paths](specs/Paths.antt) gives their meaning under any
caller in this image. The outer call and initialization take 326 moves.
Each back edge takes 328. On exit it takes 251 moves to restore the
outer caller and one more to return. The current and previous operands
recover the old tuple and dead cells. The initial visit has no previous
round. Each count must agree with the definition for the proof to check.

The executable [machine](src/lib.rt) runs a top-level call. It only
tries a block at cursor zero. [Cursor](specs/Cursor.antt) models the
full intermediate state as a bounded prefix from that point. A tick
advances by one move, including inside a nested call. The interpreter
checks how long it can wait before it needs the next frame. Both modes use
the same decoder for the next frame and the same driver in `jump`.
This gives a specialized single-move comparison. The interpreter for
the other image cannot run these methods.

The fast path accepts nonzero first arguments other than
`typemin(Int64)` and positive second arguments. Shifts have explicit
range checks. The machine can report `NotCovered` on a failed guard.
It has no implementation of the zero and overflow arms, no mutable
method table and no file checkpoint.
