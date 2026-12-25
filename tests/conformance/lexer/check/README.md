# lexer_conformance: the lexer against Julia, on the corpus

This test package checks that the proved [`lexer`](../../../../crates/verne/lexer/README.md) gives, on
each file of the lexer corpus, the tokens that Julia 1.14 gives: each one's name, length and the precedence an operator carries. Its `Checker`, `Lexes`, names
each token as Julia names it, through
[`syntax_matchers`](../../../../crates/verne/syntax/matchers/README.md), and compares; [`corpus`](../../../../crates/rattle/corpus/README.md) runs it on every file. The checker is a
library of its own, so its comparison is proved, and its test reads the corpus from `lex_files`, a
crate that `rattle_files` makes in [`tests/conformance/corpus`](../../corpus/BUILD.bazel).

## What it checks

Each `x.jl` against the `x.tokens` beside it: the lexer's tokens, as a kind name and a length, must
be the lines of the `.tokens` file (a third column, if there is one, isn't compared).

- **`lex/`:** 9 files (comments, identifiers, grapheme clusters in identifiers, invalid input, numbers,
  operators, strings, Unicode, whitespace), whose `.tokens` Julia writes (`tests/conformance/regenerate.sh`).
- **`fixed/`:** where Verne fixes a bug in Julia (ADR 0001). Their `.tokens` are written by hand;
  see [`fixed/README.md`](../../fixed/README.md).

There are no known differences: every file must agree.

## Running it

```
bazel test //tests/conformance/lexer/check:lex_test
```

Each run prints a summary, `lexer: N agree, and 0 differ as known` (in the test log on a pass). A
failure names the file (`lex/numbers.jl: differs`), then `differs at token T, byte B`, and an
`expect` failure that shows the three tokens from there on each side: ours as `Actual`, Julia's as
`Expected`. A `.jl` with no `.tokens` fails as "no expected file".

## How it is checked

- **Proofs:** `Lexes`, the comparison, is proved like any library: `proofs/Invariants.antt` holds its
  loop invariants, and it slices the `.tokens` text only within `testfiles`' spans. No unproved code
  runs in this test.
- **Marks:** `#![total]` and `#![never_panics]` (#950): each loop has a measure. The test prints
  through `corpus::run`, so it is `#[partial]`.
- **Planted:** a changed `.tokens` line was seen to fail with the file, the token, the byte and both
  windows, and to pass again when restored (#218).
- **The expectations:** presubmit reruns `regenerate.sh` with the reference Julia and fails if any
  `.tokens` changes.
