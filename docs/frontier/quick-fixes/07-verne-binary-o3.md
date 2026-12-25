# Quick fix 07: build the `verne` binary with `o3 = True`

*Issue draft, not filed. Checked 2026-12-23 against `4b500b9` and the pinned Rattle's `bazel/rules.bzl` and backend README; speed and verdict time measured in RFC 10's review at `7f00e9a`. Source: RFC 10, corrected by its review. Labels: `infra`, `area:cli`, `enhancement`.*

## Problem

`crates/verne/cli/verne/BUILD.bazel` declares the `verne` `rattle_binary` without `o3 = True`. Rattle's
rules (`rattle/bazel/rules.bzl:12`) say "A binary gets a dev build, or with `o3 = True` the fastest
code". A proved binary is compiled whole by its verdict, and "A verdict reads no object, and compiles the
library at the program's level" (`rattle/compiler/backend/README.md:56`). So the shipped binary, its
libraries included, is compiled at the dev level, and the O3 library objects that `rules.bzl:123-144`
builds never reach it. Rattle's backends share one theorem, so `o3` changes speed, not what is proved.

RFC 10's review built both, proved:

| Program | Shipped (dev level) | `o3 = True` |
|---|---|---|
| nested loops, 400 × 1000 | 2.49 s | 1.23 s (2.0×) |
| collatz summed to 10,000 | 5.88 s | 2.90 s (2.0×) |
| fib(25) | 1.00 s | 0.50 s (2.0×) |
| dispatch loop, 30,000 | 0.30 s | 0.17 s (1.8×) |

`o3` changes only the verdict's compilation, since each crate's proof is shared by both levels: the
verdict took 5.6 s against 5.3 s. `whole_program = True` added nothing.

## Fix

Add `o3 = True` to the `verne` target.

## Done when

The binary is built with `o3 = True`, with the speed-up on
`docs/frontier/research/probes/perf/{nested,collatz,fib,disp}.jl` and the verdict time measured again in
the PR.
