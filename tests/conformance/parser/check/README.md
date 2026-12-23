# parser_conformance: the parser against Julia, on the parse corpus

This test package checks that the parser gives, on each file of the parse corpus, the green tree
that Julia 1.14's JuliaSyntax gives. Its `Checker`, `Parses`, writes the parser's tree as green
text and matches it against the `.green` file with
[`syntax_matchers`](../../../../crates/verne/syntax/matchers/README.md)' `tree_is`;
[`corpus`](../../../../crates/rattle/corpus/README.md) runs it on every file. The checker is a library of
its own, and its test reads the corpus and the known differences from `parse_files`, a crate that
`rattle_files` makes in [`tests/conformance/corpus`](../../corpus/BUILD.bazel).

## What it checks

Each `x.jl` under `tests/conformance/parse` against the `x.green` beside it, as
`tests/conformance/tools/green.jl` writes JuliaSyntax's tree: each node's head with its flags, its
span, and its children. The 312 sources are mostly error cases (258 under `errors/`), with
definitions, expressions, statements, warnings and whitespace. Only the green tree is compared, not
the `.tree` files' diagnostics or values.

The files listed in [`known_differences.txt`](../known_differences.txt), with a reason after a `#`,
must still differ: today 8, each a string or character literal whose escapes or length Julia marks
as an error and Verne doesn't check yet (#70). Every other file must agree.

## Running it

```
bazel test //tests/conformance/parser/check:parse_test
```

Each run prints a summary, `parser: N agree, and K differ as known` (304 and 8 when #219 landed; in
the test log on a pass). A failure is one of:

- `PATH: differs`, then a `tree_is` failure: the smallest subtree that differs, on each side.
- `PATH: agrees now, so it leaves the known differences`: take its line out of the list.
- `PATH: listed as a known difference, but no such file`: the list is out of date.
- `PATH: no expected file`: a `.jl` without its `.green`.

## How it is checked

- **Proofs:** `Parses` is proved like any library. No unproved code runs in this test.
- **Planted:** with one entry taken off the known differences, the test failed with that file and the
  smallest subtree that differs; a listed path with no file failed as "no such file" (#219).
- **The expectations:** presubmit reruns `regenerate.sh` with the reference Julia and fails if any `.green`
  changes.
