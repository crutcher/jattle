# pow08_run_unproved: runs the proved `x^n` over an input file, for comparing with Julia

The driver half of RFC 08's `pow` spike. It reads `xbits n` lines from standard input and writes
`xbits n resultbits`, the format of `../../pow_julia.jl`, so the two outputs compare with `cmp`. It is
unproved: it only parses and prints, and the function it calls, `pow08::pow`, is proved (see
[../README.md](../README.md)).

## Running it

```bash
bazel build //docs/frontier/reviews/08/pow/run:pow08_run_unproved
python3 -I docs/frontier/reviews/08/pow_model.py gen 1000000 793 > in.txt
bazel-bin/docs/frontier/reviews/08/pow/run/pow08_run_unproved < in.txt > spike.txt
julia +1.14.0-rc1 --startup-file=no docs/frontier/reviews/08/pow_julia.jl in.txt > rc1.txt
cmp spike.txt rc1.txt
```

`n` outside `-2^12 <= n <= 3 * 2^13` prints `unsupported` in place of the result.

## How it is checked

It isn't proved (`proved = False`). The follow-up's run compared it with rc1 on all 10^6 inputs: the
outputs are the same bytes (`../../out/pow_spike.txt`).

Its pure core, `respond`, has a test of its own (`src/tests.rt`, `pow08_run_test_unproved`), as main's
crates must (docs/CRATES.md, "Tests"): four inputs with rc1's results, one of them out of range.
Standard input and output go through the test drivers' shared crate, `tests/driver`.
