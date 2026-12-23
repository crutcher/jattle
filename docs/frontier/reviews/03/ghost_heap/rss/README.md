# rss_unproved: the run-time size of a `Seen` history

A spike for the review of RFC 03 (spike 2). It measures the memory of the witness that `ghost_heap`
keeps: `rss_unproved 0 N` pushes `N` snapshots into a `Vec<Seen<u64>>`, and `rss_unproved 1 N` pushes `N`
words into a `Vec<u64>`, for comparison.

## Running it

```bash
bazel build //docs/frontier/reviews/03/ghost_heap/rss:rss_unproved
/usr/bin/time -v bazel-bin/docs/frontier/reviews/03/ghost_heap/rss/rss_unproved 0 100000000
```

It prints nothing; read "Maximum resident set size". On the review's machine, 10⁸ snapshots peaked at
1,928 KB, as 10³ did (1,932 KB), and 10⁷ words at 78,336 KB.

## How it is checked

It isn't: the target is `proved = False`, since it only reads its arguments and allocates, and its result
is a measurement. Proving it would need a contract on argument parsing, which the spike doesn't need.
