# Quick fix 02: the ledger row `stack.lowering` should say what its theorems cover

*Issue draft, not filed. Checked 2026-12-23 against `4b500b9`. Source: RFC 04, corrected by its review. Labels: `documentation`, `proof`, `area:lower`, `proof-debt`.*

## Problem

`docs/PROOFS.md:12` reads: "`stack.lowering` | lowering follows Julia's scope rules, and lowered code
runs as the reference interpreter | composed". It reads as covering the language. It doesn't:

- It rests on `program-lowers`, which covers only M4 (`crates/verne/lower/proofs/Front.antt:1976`,
  `StmtOk = … M4 …`), and the "reference interpreter" it names is the tree evaluator.
- `lower-refines` proves linearizing only, for the statements a program runs before its first
  definition (quick fix 01). From the first definition on, `run_program` runs statements by
  `eval_ir_in`, and no theorem relates that to `reval`.
- Within that, `Supp`, the premise of `lower-refines`, is `⊥` for all five definition forms
  (`crates/verne/lower/proofs/Refine.antt:4845-4849`: `r_fn_decl`, `r_type_decl`, `r_struct_decl`,
  `r_new`, `r_method`), under the comment "Definitions (#656) aren't covered: `reval` has no methods"
  (`:4844`).
- The `assuming:` text of `lower.lower-refines` and `lower.program-lowers`
  (`crates/verne/lower/PROOFS.md:16-17`) names only size bounds and nesting, so the stack's status shows
  no gap.
- #656 is closed, so no open issue tracks the gap.

## Fix

- Reword the row's claim to its coverage: "…lowered code runs as `reval` runs the resolved tree, for
  statements before a program's first definition and forms other than function, type and struct
  definitions, `new` and methods; and as the tree evaluator, for M4 programs".
- Reword the `assuming:` text of `lower.lower-refines` and `lower.program-lowers` to name `Supp`, the
  mode without method bodies (`eval_ir`, before the first definition), and M4.
- Open a `proof-debt` issue for the five `⊥` cases and the statements after a first definition, and
  point the comment at `Refine.antt:4844` to it instead of the closed #656.
- Add a row `lower.refines-definitions` with status `open: #N` (that issue), and make `stack.lowering`
  rest on it, so the stack's transitive status reads `open` until definitions are covered.

## Done when

The row and the two `assuming:` texts state their coverage, `tools/python/proof_ledger.py --claim
stack.lowering` shows the `open` row, and an open issue tracks each `⊥` form and the statements after a
first definition.
