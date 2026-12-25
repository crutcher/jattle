# treeform: proof ledger

What `treeform` claims, and how each claim stands (#369; the format is `tools/typescript/src/proof_ledger.ts`'s).

| Id | Claim | Status | Rests on |
|---|---|---|---|
| `treeform.write` | `write` is `specs.write`: the tree's text, one node on each line, or none if it nests deeper than `MAX_DEPTH` | proved: `write` | |
| `treeform.read` | `read` is `specs.read`: the tree at the start of a text and where the rest starts, or why there is none and on which line (`specs.read_line`, #1881); total on every text. Where nothing follows the tree, the end is only known to be at or past the end of the text | proved: `read` | |
| `treeform.well_formed` | `well_formed` is `specs.fits MAX_DEPTH && specs.well_formed kinds`: whether the form holds a tree | proved: `well_formed` | |
| `treeform.read-write` | the reader gives back each well-formed tree no deeper than `MAX_DEPTH` from its text, and leaves the unindented text after it | proved: `read-write` | `treeform.write`, `treeform.read` |
| `treeform.write-read` | what the reader takes is the text of the tree it gives, then the rest, byte for byte, and that tree is well formed | proved: `write-read` | `treeform.write`, `treeform.read` |
| `treeform.write-injective` | two trees with one text are one tree, if both are well formed for the same `kinds` and no deeper than `MAX_DEPTH` | proved: `write-injective` | `treeform.read-write` |
| `treeform.julia` | the form is the one that JuliaSyntax's trees are written in: each `.tree` file of the parse corpus reads, and writes back the same bytes | checked: `rewrites_every_tree` | `treeform.write`, `treeform.read` |
| `treeform.errors` | an error names the line it is on, a tree of `MAX_DEPTH` levels is read, written and dropped within a test thread's stack, and `well_formed` refuses each condition it checks. The reason and the line of each error and each `well_formed` condition are proved at build (`prove_true!`); the deep tree is run | checked: `refuses_what_is_no_tree`, `bounds_the_depth` and `checks_well_formed` | `treeform.well_formed`, `treeform.read` |
| `treeform.marks` | every function ends and never panics, but those that state an exemption with its reason (`#[partial]` and `panics_only_if` for a test); a caller's proof uses both | proved: `marks` | |
