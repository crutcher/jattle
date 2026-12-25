# cli_driver_unproved: a syntax error's report, a line at a time

Runs [`cli`](..)'s syntax error report on lines of standard input, for the differential test against
JuliaSyntax ([`tools/typescript/src/difftest.ts`](../../../../tools/typescript/src/difftest.ts) `cli`). The report is proved; this
driver is unproved because it only reads and writes.

## Running it

```sh
bazel build //crates/verne/cli/driver:cli_driver_unproved
printf 'showerror %s\n' $(printf 'x = (1 +' | xxd -p) | bazel-bin/crates/verne/cli/driver/cli_driver_unproved
```

- **Input:** one operation a line, with a text as its bytes in hex, the most significant first.
  - `showerror t` and `showerrorany t`: `t` lexed, parsed and validated
    (`syntax::validate::parse_validated`), then `cli::parse_error_text` of its diagnostics, the file
    named `FILE`. The two take their texts from different generators.
  - `stderr t`: all that `verne FILE` writes to stderr for `t` when it ends in a syntax error
    (`cli::stderr_report`); `other` for another ending, and `refused` when verne refuses a statement
    before the error, which agrees with any answer (#5).
- **Output:** the text in hex, or `ok` when no diagnostic is an error.
- **Exit code:** 1 if reading or writing fails, and 0 otherwise.

## How it is checked

- **Tests** (`src/tests.rt`, #1189): `main` is a thin host over `respond`, the driver's answer to its
  whole input, and the tests check `respond` on cases from the regression file, against what the driver
  wrote for them when the difftest agreed with Julia.
- **Unproved,** and tested only through the differential test.
- **The oracle,** [`tools/julia/difftest/cli.jl`](../../../../tools/julia/difftest/cli.jl), gives `sprint(showerror,
  err)` of JuliaSyntax's `ParseError` from `parseall`, warnings alone ignored, as `include` does; and
  for `stderr`, `include_string`'s `LoadError`, its frame and its line.
- **The operation tables:** `tools/typescript/src/difftest_gens.test.ts` checks that this driver's operations
  are those of [`tools/typescript/lib/difftest_gens/cli.ts`](../../../../tools/typescript/lib/difftest_gens/cli.ts)'s `CRATE`
  and of `cli.jl`.
