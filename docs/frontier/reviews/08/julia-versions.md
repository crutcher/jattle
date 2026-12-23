# Julia versions: a ledger seed (RFC 08, experiment piece 3)

*Review experiment, 2026-12-23, not a decision. It shows what RFC 08's `docs/julia-versions.md` would
hold, seeded from one drift run. Every row comes from `reviews/08/drift.sh` (all 434 conformance
programs whose expectations `regenerate.sh` writes) or from `reviews/08/probes/`, run on the research
machine (Ryzen 9 5950X). Builds: the reference `1.14.0-rc1` (juliaup); `1.12.6`
(`~/.local/opt/julia-1.12.6`); the nightly `1.15.0-DEV.1397`, commit `14085d322fc`
(`~/.local/opt/julia-nightly-20261223`, the same build the fidelity report used).*

Columns, as RFC 08 proposes them: what differs, the old and new text, the upstream change where it is
known, the Verne files it touches, and the class. Classes: **intended** (an upstream change Verne
follows), **upstream bug** (Verne copies or declares it), **build** (a property of one binary, not of
the version), **history** (depends on what ran before in the process), **harness** (our tools, not
Julia). "Upstream" is left as `?` where no PR was looked up: finding it is the triage step, and is
what makes the row useful at the next bump.

## 1.12.6 → 1.14.0-rc1 (how the current pin was reached)

121 expectations differ, in 89 of the 434 programs. The research probe's `drift.sh` saw 22 of them,
because it skips `lex/` and `parse/`.

| What differs | Programs | 1.12.6 | 1.14.0-rc1 | Upstream | Verne | Class |
|---|---|---|---|---|---|---|
| A type argument in a `MethodError` prints as its kind | `run.type_signatures`, `run.type_value_no_method`, `reports.function_closest_type`, `reports.type_signatures`, `reports.type_value_no_method` | `h(::Type{Int64})`; candidate `h(!Matched::Type{Integer})` | `h(::Core.TypeEgal{Int64})`; `h(::Type{!Matched{Integer}})` | ? | `types` (`Type{T}` and kinds, #562), the `MethodError` printing specs | intended |
| A syntax error prints no stack trace | `syntax_errors.{basic,call_args,columns_after_non_ascii,escape,macro_name,multiline,multiline2,parameters_first,tabs_unicode,warning_first}` | `Stacktrace:` `[2] include(…)` `@ Base ./Base.jl:306` … | the diagnostic only | ? | `cli` (what is written on a syntax error) | intended |
| A diagnostic's position | `syntax_errors.long_open` | `# Error @ FILE:4:7` | `# Error @ FILE:5:1` | JuliaSyntax, ? | `parser` diagnostics | intended |
| Evaluation order of a chain | `run.chain_order` | `213`, `21` | `123`, `12` | JuliaLowering, ? | `lower` | intended |
| A destructuring arity error moved to lowering | `run.destructure_error` | `BoundsError: attempt to access Tuple{Int64} at index [2]` | `syntax: more variables on left hand side than right hand in tuple assignment` | JuliaLowering, ? | `lower` errors | intended |
| Lowering error wording | `run.lowering_error` | `syntax: variable "x" declared both local and global` | ``syntax: global variable name `x` conflicts with an existing local variable from the same scope`` | JuliaLowering, ? | `lower` error texts | intended |
| A warning's line | `run.soft_scope` | `└ @ FILE:6` | `└ @ FILE:8` | JuliaLowering, ? | `lower` warnings | intended |
| A constructor frame's line | `reports.struct_constructor_arity`, `reports.struct_constructor_typed` | `@ Main FILE:4` | `@ Main FILE:3` | ? | `eval` frames | intended |
| Parse trees and green trees | 59 programs in `parse/` (34 `.tree`, 57 `.green`) | JuliaSyntax 1.12 | JuliaSyntax 1.14 (new token model) | #366's move | `lexer`, `parser` | intended |
| The token tool fails | 8 programs in `lex/` | `FieldError: type …RawToken has no field op_precedence` | tokens | — | `tests/conformance/tools/tokens.jl` | harness |

Each row was classified from the drift output and one `diff`, with no expectation rewritten. The
"Verne" column is a first guess from the file names; triage would confirm it with a `git grep`.

## 1.14.0-rc1 → 1.15.0-DEV.1397 (the nightly, the warning of what comes next)

| What differs | Where | 1.14.0-rc1 | nightly | Upstream | Verne | Class |
|---|---|---|---|---|---|---|
| A diagnostic's range | `parse.errors.module_without_name` (`.tree`, `.green`) | `error 8 10 Invalid module name` | `error 7 10 Invalid module name` | JuliaSyntax, ? | `parser` diagnostics | intended |
| `sin`, `cos`, `tan` by 1 ulp | `research/probes/fidelity/libm.jl`: 6,370, 6,372 and 7,181 of 200,000 inputs; no other of the 18 functions | rc1 bits | nightly bits | new `special/pi_remainders.jl` replaces `rem_pio2.jl` | math in the prelude (RFC 08 §2) | intended |
| `hash`/`objectid` of a type declared in `Main`, so `Dict{P,…}` order | `probes/typehash.jl`, `probes/dicts.jl` | e.g. `objectid(P) = 3736492431` | `3928572488` | `Main`'s `build_id` is fixed when the system image is built (`src/datatype.c:85`) | `types` store, `hash` | build |
| `objectid` of a `Float64` value | `probes/typehash.jl` (`1.5`) | `10457894881901740847` | `10457894883077102208` | the type's hash, as above | `hash` | build |
| An `IdDict`'s order | `probes/dicts.jl` | `:b, "a", 1` | `:b, 1, "a"` | identity hashes | — | build |
| The first `gensym` number | `probes/closures.jl` | `##4241` | `##4240` | one counter per process, advanced by Base's loading (`src/symbol.c`) | `lower` hygiene names (M12) | history |
| `Meta.@lower` of a closure names the helper | `probes/closures.jl` | `Base.JuliaLowering.eval_closure_type` | `Core.eval_closure_type` | ? | — (printing `Expr`, M12) | intended |

Unchanged between rc1 and the nightly: the 432 other expectations, `x^n` on 10^6 inputs
(`reviews/08/pow_*`), closure names, `Dict` order with `String`, `Int`, `Symbol` and tuple keys, the
`sum`/`prod` values, and `hash` of numbers and strings.

## Upstream bugs the pin carries (from Verne's issues, not rerun here)

| Issue | What 1.14.0-rc1 does | Class |
|---|---|---|
| #540 | `<:` unsound on tuples of unions | upstream bug |
| #579 | `<:` doesn't split a `Vararg` by length | upstream bug |
| #598 | `<:` not transitive through `Type{T}`'s kind cover | upstream bug |
| #773 | a `MethodError` prints raw world ages | upstream, compared up to renaming (quick fix 10) |
| — | `x^n` (`pow_body(::Float64, ::Integer)`) is not correctly rounded on about a quarter of inputs, because LLVM leaves the final `muladd` unfused (`reviews/08/pow_model.py`; RFC 08's review) | upstream bug candidate, not reported |

They belong in the ledger: each is behaviour Verne either copies or declares, and each can change at
a bump without any expectation in the corpus noticing.
