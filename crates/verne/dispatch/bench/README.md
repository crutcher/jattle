# dispatch_bench: a call's dispatch, with the leaf cache and without

Times what a call's dispatch costs with [`bench`](../../../rattle/bench): the search as `eval` made it for
each call before the leaf cache (#352), the store's check and then [`dispatch`](..), beside a hit in a cache
that holds the call (`probe`). The cache's claim is that both give the same answer (`lemmas/Cache.antt`);
this says how much the cache saves.

## Running it

```sh
bazel run //crates/verne/dispatch/bench:dispatch_bench > dispatch.tsv
```

- **Input:** none. `-- --against FILE` compares with an earlier report; give a full path.
- **Output:** a report on standard output, one line a benchmark, and a table on standard error, with the noise of the
  run on its last line. [`bench`'s README](../../../rattle/bench/README.md) says what both mean.
- **Names:** `dispatch/search/TABLE` and `dispatch/hit/TABLE`. `p3` is the survey's `p(xs::Integer...)`, `p(x)` and
  `p(x, ys::Int...)` (docs/design/dispatch.md), called as `p(1.0)`; `wide24` is the same with 21 methods more,
  of three arguments, which the call doesn't take.

On 24 December 2026 (O3, a load average of about 10 on 32 CPUs), the search took 687 ns for `p3` and 879 ns for
`wide24`, and a hit 1.9 ns for both. A run takes a few seconds.

## How it is checked

- **Proved** never to break `dispatch`'s requirements: the store's size and check come before each search.
  The statistics are `bench`'s, proved there.
- **Tests:** `dispatch_bench_test` runs every benchmark once, with no clock, checks the names, and that each
  cache holds its call.
- **Not checked:** the times themselves. No report is kept in the repository.
