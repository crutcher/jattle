# verne_big_unproved: verne's main, unproved and at O3, for timing RFC 02's stack runner

A copy of `verne`'s main (`crates/verne/cli/verne`) built unproved at O3, for the review of RFC 02. Its
session thread gets 1 GiB (`1 << 30`), as `verne`'s own main does. It is unproved because it exists to time the runner, and the runner's own
proofs are the RFC's subject, not this wrapper's. It differs from [../verne_small/](../verne_small/)
only in the thread's stack size.

## Running it

```bash
bazel build //docs/frontier/reviews/02/verne_big:verne_big_unproved
bazel-bin/docs/frontier/reviews/02/verne_big/verne_big_unproved PROGRAM.jl
```

[../timing/timing.sh](../timing/timing.sh) runs copies of both binaries, built from the tree before and
after the runner changed, interleaved; [../timing/results.txt](../timing/results.txt) holds the review's
runs.

## How it is checked

It isn't proved (`proved = False`). The review compared the two runners on all 76 programs of
`tests/conformance/run` and `unsupported`: the build from before the runner changed and the build from
after, on 8 MB, give the same output and exit status on each.
