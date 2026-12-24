# lower: proof ledger

What `lower` claims, and how each claim stands (#369; the format is `tools/python/proof_ledger.py`'s).

| Id | Claim | Status | Rests on |
|---|---|---|---|
| `lower.resolve` | `resolve` is `specs.resolve`, Julia's scope rules | proved: `resolve` | |
| `lower.lower` | `lower` is `specs.lower`, and its output is well formed IR | proved: `lower` | `lower.resolve` |
| `lower.run_program` | `run_program` runs each statement lowered by `eval_ir`, as `specs.run_program` | proved: `run_program` | `lower.lower`, `eval.eval_ir` |
| `lower.pause` | a program can stop between any two moves and go on: `advance` leaves what it has left to do (`whole_of`) as it was and gets nearer its end (`Nearer`), and `take_trace` takes its events out without changing the rest (#921) | proved: `advance` | `lower.run_program`, `eval.pause` |
| `lower.definitions` | a definition (#656) lowers to 1.14's statements (`declare_function`, `latestworld`, `define_method` with `Main`'s types and `Core.Any`, `latestworld`, the function), its body to code of its own (`#self#`, then its parameters, the arguments), numbered across a program's statements; `run_program` runs each statement with the bodies so far | proved: `run_one` | `lower.lower`, `eval.calls` |
| `lower.definitions-julia` | definitions, short forms, recursion, `return`, a body's own locals, redefinition, dispatch by type and `MethodError`, as Julia 1.14 runs them | checked: `runs_definitions` | `lower.definitions` |
| `lower.dot` | `a.x` lowers to `Base.getproperty(a, :x)` of the values, and `a.x = v` to `Base.setproperty!(a, :x, v)` with `v`'s operand as its value (`dot_node`), and both run as `reval`'s `dot_r` (`dot-any`, `vcall-res-by`, `set-step` in `lower-refines`, #826) | proved: `lower-refines`, assuming: the code meets its size bounds | `lower.lower` |
| `lower.dot-julia` | `a.x` and `a.x = v` read and write a field as Julia 1.14 does, even with a `getproperty` or `setproperty!` of Main's own, the assignment's value `v` | checked: `difftest lower types`, conformance `run/getproperty_own.jl`, `run/setproperty_own.jl`, `run/field_update.jl` (`a.x op= v`), and `refuses_what_it_cannot_run` (`unsupported/field_update_expr.jl`) | `lower.dot` |
| `lower.reval-monad` | reval's step is facts' `State` monad (#838, #864): a flow is facts' `Step Stop A`, `flow-core` is `st-core`, `then_r` is `bind_view` through `flow_value`, and `values_r` is `Control`'s `mapM`, so `values-len` is an instance of facts' `keeps-mapM` | proved: `values-len` | `facts.state-laws` |
| `lower.struct-ctors` | a struct lowers to its declaration and `_defaultctors`' constructors (#740): `T(x::FT…) = new(T, x…)`, and when a field's type isn't `Any` the converting `T(x…)` with `Any` parameters, each typed field `Base.convert(Core.fieldtype(Main.T, i), x)` before `new` (`struct_decl_node`, `new_fields`) | proved: `lower` | `lower.lower` |
| `lower.struct-ctors-julia` | the converting constructor converts as Julia 1.14's (`P(2.0)` is `P(2)`, `InexactError` for `P(2.5)`), and a wrong-arity call's `MethodError` lists both constructors | checked: `difftest lower types`, conformance `run/struct_convert.jl`, `run/struct_convert_inexact.jl`, `reports/struct_constructor_typed.jl` | `lower.struct-ctors`, `eval.convert` |
| `lower.lower-refines` | pass (i): lowered code runs as `reval` runs the resolved tree | proved: `lower-refines`, assuming: the code meets its size bounds | `lower.lower` |
| `lower.program-lowers` | pass (ii): an M4 program lowered and run by `eval_ir` runs as the tree evaluator `eval` runs it, with the same trace of events (#367) | proved: `program-lowers`, assuming: the code meets `lower-refines`' size bounds, and `eval` doesn't run out of nesting | `lower.lower-refines`, `eval.eval` |
| `lower.julia` | the spec's scopes and runs are Julia 1.14's | checked: `difftest lower scopes`, `difftest lower run` and `runs_as_julia` | `ast.julia` |
| `lower.marks` | every function ends and never panics, but those that state an exemption with its reason (`#[partial]` for a printer or a test, `panics_only_if` for an abort by design); a caller's proof uses both | proved: `marks` | |
