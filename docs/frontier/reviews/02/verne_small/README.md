# verne_small: verne's main at O3, for timing RFC 02's stack machine

A copy of `verne`'s main (`crates/verne/cli/verne`) built at O3, for RFC 02. Its session thread gets
8 MB (`1 << 23`), to show the explicit stack needs no large native one. It differs from [../verne_big/](../verne_big/) only in the thread's stack size.
`verne_small` is proved, as `verne` is; `verne_small_unproved` is the same code unproved, which the
review timed.

## Running it

```bash
bazel build //docs/frontier/reviews/02/verne_small:verne_small
bazel-bin/docs/frontier/reviews/02/verne_small/verne_small PROGRAM.jl
```

[../timing/timing.sh](../timing/timing.sh) runs copies of both binaries, built from the tree before and
after the runner changed, interleaved. [../timing/results.txt](../timing/results.txt) holds the
review's runs of the unproved build, and `results-proved.txt` there the follow-up's of the proved one.

## How it is checked

`verne_small` is proved: `proofs/` holds `verne`'s two short proof files, renamed for this crate.
`verne_small_unproved` isn't (`proved = False`). The review compared the two runners on all 76
programs of `tests/conformance/run` and `unsupported`: the build from before the runner changed and
the build from after, on 8 MB, give the same output and exit status on each. The follow-up compares
the proved builds on all of them again.
