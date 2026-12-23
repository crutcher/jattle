# Quick fix 01: docs/SPEC.md says lowering has no semantic theorem, but two theorems check parts of it

*Issue draft, not filed. Checked 2026-12-23 against `4b500b9`. Source: RFC 04, corrected by its review. Labels: `documentation`, `spec`, `area:lower`.*

## Problem

`docs/SPEC.md:155-157` says: "So lowering is part of the definition and has no semantic theorem. Its
claims are structural." That was true before #656's evaluator. Lowering now has two semantic theorems,
and each covers less than "lowering" reads:

- `lower-refines` (`crates/verne/lower/proofs/Refine.antt:5214`) relates lowered code run by `eval_ir`
  to the resolved tree run by `reval`. Its subject is the tree after desugaring and scope resolution, so
  it proves linearizing only. And `eval_ir` runs no method bodies: `run_program` runs a program's first
  definition and every statement after it by `eval_ir_in` (`crates/verne/lower/specs/Run.antt:90-92`,
  `:96-99`), and a definition is a method, `function f end`, `abstract type` or `struct`
  (`has_def`, `crates/verne/lower/specs/Desugar.antt:423-427`). So it covers the statements a program
  runs before its first definition, and no theorem covers the ones after.
- `program-lowers` (`crates/verne/lower/proofs/Front.antt:2206`) relates whole programs to the tree
  evaluator, for M4 programs only (`StmtOk`, `Front.antt:1976`).

`crates/verne/lower/README.md:172` documents `lower-refines`. A reader who trusts SPEC.md is told there
is no semantic theorem. Two other places overstate it: `lower/README.md:179` says `Supp` "covers every
form `lower` lowers", though it is `⊥` for the five definition forms (quick fix 02), and
`lower/specs/Reval.antt:9-10` says keyword calls, `for` and destructuring are "not yet" in `reval`,
though all three are now.

## Fix

Replace the sentence with what holds: lowering is part of the definition, and two theorems check parts
of it against independent semantics. `lower-refines` checks linearizing against `reval`, for the
statements a program runs before its first definition, except the five definition forms. `program-lowers`
checks M4 programs against the tree evaluator. Nothing yet covers a statement from a program's first
definition on. In the same PR, correct `lower/README.md:179` and `lower/specs/Reval.antt:9-10`.

## Done when

SPEC.md's Lowering section names both theorems and what each covers, says what neither covers, and links
the lower crate's README; `lower/README.md:179` and `Reval.antt:9-10` agree with it.
