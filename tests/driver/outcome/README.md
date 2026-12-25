# driver_outcome: an evaluator's results, as the differential test writes them

Writes an evaluator's results as [`tools/julia/difftest/programs.jl`](../../../tools/julia/difftest/programs.jl)
writes Julia's, for the drivers of [`eval`](../../../crates/verne/eval/driver) and
[`lower`](../../../crates/verne/lower/driver). It is a package apart from
[`driver`](..), whose input, output and hex it uses, so that the other drivers don't depend
on `eval` (#1098). It is proved to end and never panic, though the drivers aren't.

**Use it when** a driver runs Julia programs and its answers are compared with Julia's.

**Not for** a driver that doesn't evaluate (use [`driver`](..) alone), or for code that ships.

| Function | Does |
|---|---|
| `put_outcome(out, o)` | `i` and a word in hex, `f` and a float's bits, `true`, `false`, `nothing`, `t` and what `print` writes of a tuple, or `r` and of a range, in hex, or the exception's name |
| `put_printed(out, bytes)` | a space, then the bytes in hex, or `-` for none |

## Running it

It is a library, not run on its own: a driver names `//tests/driver/outcome:driver_outcome`
in its `deps` and does `use driver_outcome::{put_outcome, put_printed}`. To see it work,
run `tools/typescript/src/difftest.ts eval` or `lower`.

## How it is checked

- **Tests** (`src/tests.rt`, #1189): each kind of outcome and the word and printed-text writers, as
  the difftest reads them. The test target is `driver_outcome_test`.
- **Proofs:** it ends, never panics, and only allocates. What it writes is not proved.
- **Through the drivers:** `eval`'s and `lower`'s differential tests write every answer through
  `put_outcome` and compare it with Julia's; a bug here shows as a difference in both at once.

## Pitfalls

- **A mutable instance is written `Unsupported`,** as the oracle writes any value that it has no form for, so the
  two agree there without having compared the value.
