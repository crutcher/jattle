# parser_conformance: parse tests, a source and its tree

This test package runs the parse tests of `tests/conformance/parse`. A parse test is a source, `x.jl`, and the tree it should parse to, `x.tree`, in the `.tree` form ([`treeform`](../../../../crates/util/treeform/README.md); one node a line, as `tests/conformance/tools/tree.jl` writes JuliaSyntax's `SyntaxNode`). It is layer 3 of [#755](https://github.com/crutcher/verne/issues/755): parse tests are data, not trees built in Rattle.

## What it checks

Each test of `tests/conformance/parse`, 321 today, mostly error cases. Two checkers run on the corpus, through [`corpus`](../../../../crates/rattle/corpus/README.md):

- **`Projects`, every test:** [`syntax_treeform`](../../../../crates/verne/syntax_treeform/README.md)'s `passes` (through `passes_why`): the parser's validated tree of `x.jl` (`syntax::validate::try_parse_validated`, which marks bad escapes and long characters as Julia does, and has none for a source of 2^60 bytes or more), projected by `project`, and the tree `x.tree` reads to (kinds unread; the diagnostics after it are left) are both there, the projection is well formed, and they are written alike. `passes` is proved equal to `specs.passes`, and syntax_treeform's [`proofs/Pair.antt`](../../../../crates/verne/syntax_treeform/proofs/Pair.antt) proves what a pass gives (`passes-tree`): `read false T ≡ Ok (u, rest)` and `parsed d s ≡ some u`, the source parses to the expected tree.
- **`Greens`, the tests with an `x.green`:** the parser's green tree (`syntax_matchers::tree::green`) against JuliaSyntax's, as `tests/conformance/tools/green.jl` writes it: each node's head with its flags, its span, and its children, trivia included. It is keyed by the `.green` files, each checked against the `.jl` beside it, so a test with no `.green` isn't a failure.

A failure from either shows the smallest subtree that differs, with [`syntax_matchers`](../../../../crates/verne/syntax/matchers/README.md)' `tree_is`.

## Adding a parse test

1. Write the source as `tests/conformance/parse/GROUP/NAME.jl`. The groups are `definitions`, `errors` (a source that doesn't parse: its tree has error nodes, and diagnostics follow it), `expressions`, `statements`, `warnings` and `whitespace`.
2. Write its tree as `NAME.tree` beside it, one of two ways:
   - from Julia: `tools/shell/julia_probe.sh tests/conformance/tools/tree.jl tests/conformance/parse/GROUP/NAME.jl > tests/conformance/parse/GROUP/NAME.tree` (the reference Julia, from anywhere; `tests/conformance/regenerate.sh` does every file);
   - by hand, in the same form: `(head` for an inner node with its flags (`call-i`, `tuple-p`), each child two spaces further in, a leaf as JuliaSyntax shows it (a name normalized, a literal as `repr` writes its value: `1_000` is `1000`), and each `)` after the last child of the node it closes. Diagnostics after the tree are optional; the check doesn't read them. When Julia is on the path, presubmit's `regenerate.sh` rewrites the file with Julia's, so a tree written wrong fails there.
3. Run `bazel test //tests/conformance/parser/check:parse_test`. A new file is in the corpus by its glob; nothing else needs listing.
4. If Verne's parser doesn't give that tree yet, list `NAME.jl` in [`known_differences.txt`](../known_differences.txt) with the cause after a `#`, and file or cite the issue.

A `.green` is optional, for a test whose trivia, spans or leaf kinds matter: write it with `tests/conformance/tools/green.jl` (it can't be written by hand with any ease). `regenerate.sh` rewrites each `.green` that exists, and adds none.

`expressions/where.jl` (`where` outside a signature) was the first test added as a pair alone.

## What the two checks catch

The `.tree` comparison doesn't subsume the `.green` one, nor the reverse, so both stay. At #755 layer 3, four simulated parser bugs were each applied to the parser's nodes before both checkers, on the 321 tests:

| Simulated bug | `.tree` failures | `.green` failures |
|---|---|---|
| a comment labelled as whitespace | 0 | 13 |
| each inner node's span one byte too long | 0 | 320 |
| an identifier labelled as an operator (`+`) | 1 (a string macro's name) | 263 |
| `parens` around two children made a tombstone | 1 | 31 |

The `.tree` form drops trivia, spans and each leaf's kind, and splices `parens` around one child; the parser gets all of those right only if the `.green` check says so. The other way, a `.green` shows no leaf's text, so only the `.tree` check sees a literal's value, as `syntax`'s `literal` and `escapes` read it: today both `Float32` differences (#1523) agree as green trees and differ as trees.

## Known differences

- [`known_differences.txt`](../known_differences.txt), the `.tree` check's, lists sources (`.jl` paths): today 2, `literals.jl` and `float_underflow.jl`, both **`Float32` literals**, shown as written where Julia shows the value's shortest digits (`1f-2` for `0.01f0`, #1523).
- [`green_known_differences.txt`](../green_known_differences.txt), the `.green` check's, lists `.green` paths: none today.

A listed test must still differ, and a listed path must be a file of the corpus. Every other test must agree.

## Running it

```
bazel test //tests/conformance/parser/check:parse_test
```

Each run prints two summaries, `parser: N agree, and K differ as known` (319 and 2 at #755 layer 3) and `parser (green): N agree, and K differ as known` (320 and 0; in the test log on a pass). A failure is one of:

- `PATH: differs`, then a `tree_is` failure: the smallest subtree that differs, ours first; or why there is no tree to compare (`the expected tree doesn't read: …`, `the parse isn't one tree`, `… too deep to write`).
- `PATH: agrees now, so it leaves the known differences`: take its line out of the list.
- `PATH: listed as a known difference, but no such file`: the list is out of date.
- `PATH: no expected file`: a `.jl` without its `.tree`, or a `.green` without its `.jl`.

## How it is checked

- **Proofs:** the package is `#![total]` and `#![never_panics]`; `passes_why` is proved equal to `specs.passes`, so the checker's verdict is the proved claim's, and the explanation it writes on a failure can't change it.
- **Planted:** a hand-edited `where.tree` (`Integer` for `Real`) failed with that file and the line that differs; `literals.jl` taken off the known differences failed as "differs". Before the merge, the projection's check had failed the same way with `unary.jl` taken off its list, and the green check with a listed path that is no file (#219).
- **The expectations:** presubmit reruns `regenerate.sh` with the reference Julia and fails if any `.tree` or `.green` changes.
