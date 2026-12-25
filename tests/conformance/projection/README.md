# projection_conformance: the parse tree's projection against Julia, on the parse corpus

This test package checks that [`syntax_treeform`](../../../crates/verne/syntax_treeform/README.md)'s `project`, applied to the parser's tree of each file of the parse corpus, gives the tree that Julia 1.14's JuliaSyntax gives: the `.tree` file beside it, which `tests/conformance/tools/tree.jl` wrote from JuliaSyntax's `SyntaxNode`. Its `Checker`, `Projects`, reads that file with [`treeform`](../../../crates/util/treeform/README.md)'s `read` (kinds unread), writes both trees with `write`, and matches them line by line with [`syntax_matchers`](../../../crates/verne/syntax/matchers/README.md)' `tree_is`; [`corpus`](../../../crates/rattle/corpus/README.md) runs it on every file. It is #755's check of layer 2 against JuliaSyntax; layer 3 is to fold it into the parser's own check.

## What it checks

Each `x.jl` under `tests/conformance/parse` against the `x.tree` beside it: 320 programs, mostly error cases. Only the tree is compared, not the diagnostics after it. Presubmit regenerates the `.tree` files with the reference Julia when it is on the path, so the expectations are JuliaSyntax's own.

The files listed in [`known_differences.txt`](known_differences.txt), with their cause after a `#`, must still differ: today 13. All come from literals whose values the projection doesn't show yet:

- **`Float32` literals** (2 files), shown as written where Julia shows the value's shortest digits: `1f-2` for `0.01f0` (#1523). Other numbers show their values (#1513);
- **strings and characters** (2), with escapes that Julia decodes or a `"` that its `repr` escapes (#70);
- **raw strings** (2), whose backslashes and `$` Julia's `repr` escapes (#70);
- **the parser's own differences** (7), the files of `tests/conformance/parser/known_differences.txt`: escapes and long characters that Julia marks as error leaves and the parser doesn't check yet (#70).

Every other file must agree, 307 today.

## Running it

```
bazel test //tests/conformance/projection:projection_test
```

Each run prints a summary, `projection: N agree, and K differ as known` (307 and 13 at #1513's numbers; in the test log on a pass). A failure is one of:

- `PATH: differs`, then a `tree_is` failure: the smallest subtree that differs, ours first, then Julia's.
- `PATH: agrees now, so it leaves the known differences`: take its line out of the list.
- `PATH: listed as a known difference, but no such file`: the list is out of date.
- `PATH: no expected file`: a `.jl` without its `.tree`.

## How it is checked

- **Proofs:** `Projects` and `rows` are proved total and free of panics like any library; no unproved code runs in this test.
- **Planted:** with `unary.jl` taken off the known differences, the test failed with that file and the subtree that differs (`+1` against Julia's `1`). When numbers came to show their values (#1513), the five files that started to agree each failed it until they left the list.
- **The expectations:** the `.tree` files are `tree.jl`'s, rewritten by presubmit's `regenerate.sh` with the reference Julia.
