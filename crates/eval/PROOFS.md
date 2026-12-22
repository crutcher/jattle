# eval: proof ledger

What `eval` claims, and how each claim stands (#369; the format is `tools/proof_ledger.py`'s).

| Id | Claim | Status | Rests on |
|---|---|---|---|
| `eval.eval` | `eval` is `specs.eval`, the tree interpreter, M4's reference spec | proved: `eval` | |
| `eval.eval_ir` | `eval_ir` is `specs.eval_ir`, the step function over IR, its effects a trace (#367) | proved: `eval_ir` | |
| `eval.julia` | the builtins and the evaluators are Julia 1.14's on M4's and M5's programs | checked: `difftest eval run`, `difftest eval call` and `runs_as_julia` | |
| `eval.define` | `declare_function`, `define_method` and `latestworld` (#654) are `specs/Define.antt`'s and `EvalIr.antt`'s `declare_m`, `define_m` and `with_world`: a new function bound as a constant, in a new world; a method's entry, live from the next world, for named argument types; the frame moved to the newest world | proved: `declare_stmt` | `types.declare_function`, `types.tuple_of` |
| `eval.define-julia` | a function declared, redeclared and given a method, and what is refused, as Julia 1.14 lowers and runs it | checked: `defines_a_function`, `refuses_what_it_cant_define` | `eval.define` |
| `eval.type_named` | `define::type_named` is `specs/Define.antt`'s `type_named`: `Any`, `Int` (`Int64`), or the declaration of that name | proved: `type_named` | |
| `eval.arg_types` | `define::arg_types` is `arg_types`: each operand a global naming a type | proved: `arg_types` | `eval.type_named` |
| `eval.declare` | `define::declare` is `declare_defs`: the function's own declaration, and a new world | proved: `declare` | `types.declare_function` |
| `eval.define_defs` | `define::define` is `define_defs`: the method's entry, live from the next world, and whether it was added; the signature's nodes interned either way | proved: `define` | `types.tuple_of` |
| `eval.binding_case` | `define::binding_case` and `define::fn_decl` are their specs: what a binding allows a declaration, and the function it holds | proved: `binding_case` | |
| `eval.define_const` | `process::define_const` is `specs/Process.antt`'s `define_const`: the name bound as a constant, in its place | proved: `define_const` | |
