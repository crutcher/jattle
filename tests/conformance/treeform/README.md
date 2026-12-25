# tree_conformance: the `.tree` form on the parse corpus

This test package reads each `.tree` file of the parse corpus with [`treeform`](../../../crates/util/treeform/README.md) and writes its tree back. The files are JuliaSyntax's trees, written by `tests/conformance/tools/tree.jl`, and reach the test through `tree_files`, a crate that `rattle_files` makes in [`tests/conformance/corpus`](../corpus/BUILD.bazel).

## What it checks

For each of the 320 `.tree` files under `tests/conformance/parse`, with kinds read and without:

- `read` takes it, and `write` gives the tree's part of the file back byte for byte;
- what follows the tree is one of `tree.jl`'s diagnostics (`error` or `warning`, then a tab), or nothing.

It fails if it finds fewer than 320 trees, so a corpus that went missing can't pass. It doesn't compare the trees with Verne's parser: that is layer 3 of [#755](https://github.com/crutcher/verne/issues/755).

## Running it

```
bazel test //tests/conformance/treeform:tree_test
```

Each failure is a line `PATH: WHY`: a `Reason` in words when the file doesn't read, or what differs when it does.

## How it is checked

- **Proofs:** none here, since the test is `#[cfg(test)]` code. `treeform`'s contracts and theorems are proved in its own crate.
- **Planted:** a corpus file whose indentation or closers were changed failed with its path and the reason.
- **The files:** presubmit reruns `regenerate.sh` with the reference Julia and fails if any `.tree` changes.
