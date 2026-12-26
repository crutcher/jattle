# One interpreter move in `total`

This is a separate stackless interpreter for one method of the
[programs image](../../stackless/basis/src/ProgramsImage.antt), event 317.
It gives the compiled vector loop a fallback at every budget.

From the repository root, run

```sh
nice -n 19 bazel test --jobs=1 //docs/frontier/rfc02/emit/reader:reader_test
```

`reader::start(xs)` takes the first quiet move of `total(xs)`, the dispatch.
Start the move count at one. `reader::tick(&mut machine)` takes one quiet
move and returns true, or returns false without changing the represented
state. A result in `machine.over` means the call has ended.

The [decoder](src/lib.rt) is written by hand. It reads the program counter
and the operands of one statement, checks the call target and computes the
effect. Every tick repeats these checks. The caller stays at the statement
throughout a nested call. The cursor counts moves into that call. The
[model](specs/Lib.antt) gives it the full state after exactly that many
moves, including the inner frames. The effect is written on the last move.
The `getindex` test stops after 41 of its 42 moves.

This adapter handles a single top-level call on one read-only vector of
Int64 words. Its heap extends the image with a vector and its backing
memory at object numbers 217 and 218. Neither has an address or spare
cells. Allocating the vector in Julia is outside the run. The interpreter
can refuse a bad call target, an out-of-bounds read or an unsupported
statement. It has no writer, general array dispatch or checkpoint codec.
