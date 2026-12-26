# A stackless interpreter for Julia code, proved against the definition

It runs code that Julia itself lowered. Every call is a frame in a vector and none is on the native stack, so a run can be stopped after any move, stored, and
finished in another process. It's written in Rattle and proved against the [definition](../definition): the contract of `run` in `src/lib.rt` says

> it made `n` moves, at most the budget; the state is what the definition gives after `n` moves; and it says why it stopped: *over*, *budget*, *waiting for an answer*, or
> *not covered*.

The contract names no case that's covered (`basis/src/Prefix.antt`, `Report`). It held when the interpreter refused everything, and doesn't change when it learns more.

**What it covers is very little so far:** the functions `f`, `s` and `gcds` of [unknown-inputs](../unknown-inputs) and a recursive countdown (`depth.jl`), with the eleven small
methods they call, from two images that are built in. No objects in memory, no input, one thread. The first image is a copy, since the numbers of its methods are in the code
(`bun lower.ts` makes that code again).

| | |
|---|---|
| One move | 49 to 62 ns (`s`, `gcds`, `down`) |
| Depth | 1,000,001 frames, 257 bytes each |
| Stopped and taken up again in a new process | at all 301 places of five runs, with the same end |
| Size | 760 lines of Rattle, some 500 of proof and specification |

```sh
nice -n 19 bazel test //docs/frontier/rfc02/stackless/...            # builds with all proofs
demo=bazel-bin/docs/frontier/rfc02/stackless/demo/demo
$demo 1000000 gcds 12 18                                              # budget, function, arguments
$demo 8 save 3 > s.bin && $demo 100 resume < s.bin                    # s(3), split after 8 moves
```

**What isn't proved:** that Julia's code was exported rightly into the image, Rattle's compiler, and that the interpreter gets on: it may refuse a move, and says so.
