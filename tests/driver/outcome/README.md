# driver_outcome_unproved: an evaluator's results, as the differential test writes them

Writes an evaluator's results as [`tools/julia/difftest/programs.jl`](../../../tools/julia/difftest/programs.jl)
writes Julia's, for the drivers of [`eval`](../../../crates/verne/eval/driver) and
[`lower`](../../../crates/verne/lower/driver). It is a package apart from
[`driver_unproved`](..), whose input, output and hex it uses, so that the other drivers don't depend
on `eval` (#1098). It is unproved because drivers only read and write; #140 would put the drivers'
IO in one proved place.


| Function | Does |
|---|---|
| `put_outcome(out, o)` | `i` and a word in hex, `f` and a float's bits, `true`, `false`, `nothing`, `t` and what `print` writes of a tuple, or `r` and of a range, in hex, or the exception's name |
| `put_printed(out, bytes)` | a space, then the bytes in hex, or `-` for none |
| `put_word(out, w)` | a word in hex, `0` for zero |

## Running it

It is a library, not run on its own: a driver names `//tests/driver/outcome:driver_outcome_unproved`
in its `deps` and does `use driver_outcome_unproved::{put_outcome, put_printed}`. To see it work,
run `tools/python/difftest.py eval` or `lower`.

## How it is checked

- **Tests** (`src/tests.rt`, #1189): each kind of outcome and the word and printed-text writers, as
  the difftest reads them. The test target is `driver_outcome_test_unproved`.
- **Unproved,** with no tests of its own.
- **Through the drivers:** `eval`'s and `lower`'s differential tests write every answer through
  `put_outcome` and compare it with Julia's; a bug here shows as a difference in both at once.
