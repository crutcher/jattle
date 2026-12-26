# Quick fix 05: a 100,000-iteration loop runs out of fuel

*Issue draft, not filed. Checked 2026-12-23 with the `verne` binary built from `main` that morning; the caps measured in RFC 10's review at `7f00e9a`; the code rechecked at `4b500b9`. Source: RFC 10, corrected by its review. Labels: `bug`, `area:cli`, `area:eval`.*

## Problem

```julia
function f(n)
 s = 0
 i = 0
 while i < n
  i += 1
  s += i
 end
 s
end
println(f(100000))
```

Julia 1.14.0-rc1 prints `5000050000`. `verne` prints `ERROR: verne ran out of fuel` and exits 1.

The CLI gives each top-level statement `FUEL = 1000000` steps (`crates/verne/cli/src/lib.rt:36`,
`crates/verne/cli/specs/Lib.antt:74-75`), one per IR statement, and a call runs on what its statement
has left (quick fix 04). So any one loop, at top level or in a function, stops after about a million IR
statements:

- the loop above costs 15 statements an iteration, and runs out at 66,666 iterations;
- `docs/frontier/research/probes/perf/loop.jl`'s loop costs 17, runs at 58,822 iterations and runs out
  at 58,823;
- a top-level `for` that updates a `global` costs 16, and runs out at 62,500.

## Fix

Separate the CLI's budget from the tests' budgets: the CLI passes a budget large enough that no realistic
program meets it (for example 2^62), and the tests keep small ones so a diverging test ends quickly. This
fits #664 (one budget for the whole run, quick fix 04) and needs fuel monotonicity (#346) for the claims
to read "for all sufficient fuel".

## Done when

The program above prints `5000050000`, and a conformance program with a long loop guards it. A program
that never ends then runs until it is killed, as it does in Julia, and that is intended.
