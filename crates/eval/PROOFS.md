# eval: proof ledger

What `eval` claims, and how each claim stands (#369; the format is `tools/proof_ledger.py`'s).

| Id | Claim | Status | Rests on |
|---|---|---|---|
| `eval.eval` | `eval` is `specs.eval`, the tree interpreter, M4's reference spec | proved: `eval` | |
| `eval.eval_ir` | `eval_ir` is `specs.eval_ir`, the step function over IR, its effects a trace (#367) | proved: `eval_ir` | |
| `eval.julia` | the builtins and the evaluators are Julia 1.14's on M4's and M5's programs | checked: `difftest eval run`, `difftest eval call` and `runs_as_julia` | |
