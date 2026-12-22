# eval: proof ledger

What `eval` claims, and how each claim stands (#369; the format is `tools/python/proof_ledger.py`'s).

| Id | Claim | Status | Rests on |
|---|---|---|---|
| `eval.eval` | `eval` is `specs.eval`, the tree interpreter, M4's reference spec | proved: `eval` | |
| `eval.eval_ir` | `eval_ir` is `specs.eval_ir`, the step function over IR, its effects a trace (#367) | proved: `eval_ir` | |
| `eval.julia` | the builtins and the evaluators are Julia 1.14's on M4's and M5's programs | checked: `difftest eval run`, `difftest eval call` and `runs_as_julia` | |
| `eval.builtin-values` | Base's operations are function values (#667): `base_name` gives operation `k`'s as `function (builtins-COUNT + k - 1) NAME` (`fn_of_op`), its declaration seeded in `start` (`add_fn_decls`); a call of a global of Main reads its value (Base's behind a name Main doesn't bind or imports) and calls it: a builtin's function or a type that converts is that builtin by its name (`value_op`, `canon`), in `eval`, `eval_ir` and lowering's `reval` alike (667c-1) | proved: `eval_ir` | `eval.eval_ir` |
| `eval.names-agree` | each operation's function name is in the builtins' table under that operation: `op_of (canon k) ≡ k` for `k` from 1 to `OPS` (#708) | proved: `canon-op` | |
| `eval.builtin-values-julia` | those values print, compare and dispatch as Julia 1.14's | checked: `builtins_are_function_values`, `calls_a_builtins_value`, `calls_types_that_convert`, conformance `run/function_values.jl`, `run/function_value_calls.jl`, `run/calls_through_values.jl` and `run/callee_first.jl` | `eval.builtin-values` |
| `eval.define` | `declare_function`, `define_method` and `latestworld` (#654) are `specs/Define.antt`'s and `EvalIr.antt`'s `declare_m`, `define_m` and `with_world`: a new function bound as a constant, in a new world; a method's entry, live from the next world, for its argument types read as values (#655); the frame moved to the newest world | proved: `declare_stmt` | `types.declare_function`, `types.tuple_of` |
| `eval.define-julia` | a function declared, redeclared and given a method, and what is refused, as Julia 1.14 lowers and runs it | checked: `defines_a_function`, `refuses_what_it_cant_define` | `eval.define` |
| `eval.calls` | a call reads its callee's value first, a global of Main (Base's behind a name Main doesn't bind or imports) or a statement's value, and a value a builtin runs is that builtin by its name (#656, #667, `user_call`); a call of a function of Main (#654) is `EvalIr.antt`'s `apply`: dispatch on `Tuple{typeof(f), typeof(x)…}` in the frame's world; the method's body run by `runner` in a frame of its own (slot 1 the function, then the arguments) with the caller's process and world, one level down; `MethodError` for no method or an ambiguity; `StackOverflowError` at `depth` (100,000, #663); a call out of fuel ends the run so (`out_of_calls`) | proved: `run_program` | `dispatch.code`, `types.typeof`, `eval.define` |
| `eval.ambiguity` | `ambiguity::ambiguity` is `specs/Ambiguity.antt`'s `ambiguity`: an ambiguous call's candidates, their texts and sites, and the fix (#642) | proved: `ambiguity` | `types.meet`, `dispatch.code` |
| `eval.ambiguity-julia` | an ambiguity's report as Julia 1.14 writes it (conformance `reports/`: `method_ambiguous`, `ambiguous_three`, `ambiguous_beaten`) | checked: `reports_runtime_errors_as_julia` | `eval.ambiguity` |
| `eval.calls-julia` | calls, recursion, `MethodError`, stack overflow and a call in an older world, as Julia 1.14 runs them | checked: `calls_a_method`, `recurs`, `overflows_the_stack`, `calls_in_its_world`, `calls_main_with_base_behind` | `eval.calls` |
| `eval.type_handles` | `define::type_handles` is `specs/Define.antt`'s `type_handles`: each argument type a type value, read as the code reads any value, and its handle (#655) | proved: `type_handles` | `types.type_value` |
| `eval.declare` | `define::declare` is `declare_defs`: the function's own declaration, and a new world | proved: `declare` | `types.declare_function` |
| `eval.define_defs` | `define::define` is `define_defs`: the method's entry, live from the next world, and whether it was added; the signature's nodes interned either way | proved: `define` | `types.tuple_of` |
| `eval.binding_case` | `define::binding_case` and `define::fn_decl` are their specs: what a binding allows a declaration, and the function it holds | proved: `binding_case` | |
| `eval.define_const` | `process::define_const` is `specs/Process.antt`'s `define_const`: the name bound as a constant, in its place | proved: `define_const` | |
