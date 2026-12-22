# lower: proof ledger

What `lower` claims, and how each claim stands (#369; the format is `tools/proof_ledger.py`'s).

| Id | Claim | Status | Rests on |
|---|---|---|---|
| `lower.resolve` | `resolve` is `specs.resolve`, Julia's scope rules | proved: `resolve` | |
| `lower.lower` | `lower` is `specs.lower`, and its output is well formed IR | proved: `lower` | `lower.resolve` |
| `lower.run_program` | `run_program` runs each statement lowered by `eval_ir`, as `specs.run_program` | proved: `run_program` | `lower.lower`, `eval.eval_ir` |
| `lower.lower-refines` | pass (i): lowered code runs as `reval` runs the resolved tree | proved: `lower-refines`, assuming: the code meets its size bounds | `lower.lower` |
| `lower.program-lowers` | pass (ii): an M4 program lowered and run by `eval_ir` runs as the tree evaluator `eval` runs it, with the same trace of events (#367) | proved: `program-lowers`, assuming: the code meets `lower-refines`' size bounds, and `eval` doesn't run out of nesting | `lower.lower-refines`, `eval.eval` |
| `lower.julia` | the spec's scopes and runs are Julia 1.14's | checked: `difftest lower scopes`, `difftest lower run` and `runs_as_julia` | `ast.julia` |
