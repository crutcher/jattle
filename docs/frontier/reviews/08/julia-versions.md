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
Julia). "Upstream" names the change, or says how far the search went: finding it is the triage step,
and is what makes the row useful at the next bump. The seed named no change on 16 rows; RFC 08's follow-up
(item 6) filled them from `git log v1.12.6..v1.14.0-rc1` and `v1.14.0-rc1..14085d322fc`, and split
lowering from parsing by running the programs under rc1 with `JULIA_USE_FLISP_LOWERING=true`.

## 1.12.6 → 1.14.0-rc1 (how the current pin was reached)

121 expectations differ, in 89 of the 434 programs. The research probe's `drift.sh` saw 22 of them,
because it skips `lex/` and `parse/`.

| What differs | Programs | 1.12.6 | 1.14.0-rc1 | Upstream | Verne | Class |
|---|---|---|---|---|---|---|
| A type argument in a `MethodError` prints as its kind | `run.type_signatures`, `run.type_value_no_method`, `reports.function_closest_type`, `reports.type_signatures`, `reports.type_value_no_method` | `h(::Type{Int64})`; candidate `h(!Matched::Type{Integer})` | `h(::Core.TypeEgal{Int64})`; `h(::Type{!Matched{Integer}})` | `e7fe47b022` (#62001, "type system: Add TypeEgal kind": dispatch specializes a type argument on `TypeEgal`) | `types` (`Type{T}` and kinds, #562), the `MethodError` printing specs | intended |
| A syntax error prints no stack trace | `syntax_errors.{basic,call_args,columns_after_non_ascii,escape,macro_name,multiline,multiline2,parameters_first,tabs_unicode,warning_first}` | `Stacktrace:` `[1] top-level scope` `@ FILE:3`, then `[2] include(…)` `@ Base ./Base.jl:306` … | `[1] top-level scope` `@ FILE:3:11`, and no other frame | the frames: `8a715128c5` (#62391, "tighten up the stacktrace scrubbing story": a script's trace is cut at the driver's `__script_entry_include`, `base/client.jl:104`, cut by `scrub_repl_backtrace`, `:136`); rc1 under `JULIA_USE_FLISP_LOWERING=true` cuts them too. The column: JuliaLowering, the default from `e209ca9569` (#63890); under flisp lowering rc1 prints `@ FILE:3` (follow-up item 6) | `cli` (what is written on a syntax error) | intended |
| A diagnostic's position | `syntax_errors.long_open` | `# Error @ FILE:4:7` | `# Error @ FILE:5:1` | JuliaSyntax, not lowering: rc1 under flisp lowering prints `5:1` too. 1.12.6 used JuliaSyntax `29ec5226` (`deps/JuliaSyntax.version` at `v1.12.6`, branch `release-1.12`); rc1 vendors it in `JuliaSyntax/`, with its history merged. The commit between them was not bisected | `parser` diagnostics | intended |
| Evaluation order of a chain | `run.chain_order` | `213`, `21` | `123`, `12` | JuliaLowering, the default from `e209ca9569` (#63890): rc1 under `JULIA_USE_FLISP_LOWERING=true` prints 1.12.6's text (follow-up item 6) | `lower` | intended |
| A destructuring arity error moved to lowering | `run.destructure_error` | `BoundsError: attempt to access Tuple{Int64} at index [2]` | `syntax: more variables on left hand side than right hand in tuple assignment` | JuliaLowering, the default from `e209ca9569` (#63890): rc1 under `JULIA_USE_FLISP_LOWERING=true` prints 1.12.6's text (follow-up item 6) | `lower` errors | intended |
| Lowering error wording | `run.lowering_error` | `syntax: variable "x" declared both local and global` | ``syntax: global variable name `x` conflicts with an existing local variable from the same scope`` | JuliaLowering, the default from `e209ca9569` (#63890): rc1 under `JULIA_USE_FLISP_LOWERING=true` prints 1.12.6's text (follow-up item 6) | `lower` error texts | intended |
| A warning's line | `run.soft_scope` | `└ @ FILE:6` | `└ @ FILE:8` | JuliaLowering, the default from `e209ca9569` (#63890): rc1 under `JULIA_USE_FLISP_LOWERING=true` prints 1.12.6's text (follow-up item 6) | `lower` warnings | intended |
| A constructor frame's line | `reports.struct_constructor_arity`, `reports.struct_constructor_typed` | `@ Main FILE:4` | `@ Main FILE:3` | JuliaLowering, the default from `e209ca9569` (#63890): rc1 under `JULIA_USE_FLISP_LOWERING=true` prints 1.12.6's text (follow-up item 6); not `be15e12bf6` (#61036, constructors made in Julia), which flisp lowering on rc1 also has | `eval` frames | intended |
| Parse trees and green trees | 59 programs in `parse/` (34 `.tree`, 57 `.green`) | JuliaSyntax 1.12 | JuliaSyntax 1.14 (new token model) | mainly `5a2b7c5708` (#62000, one `K"Operator"` head for all operators) and `3c712a9ca1` (#60706, kind changes for the `Expr`-structured tree); JuliaSyntax's own history is merged into `v1.12.6..v1.14.0-rc1`, so other commits may add to it (not bisected). Verne followed it in #366 | `lexer`, `parser` | intended |
| The token tool fails | 8 programs in `lex/` | `FieldError: type …RawToken has no field op_precedence` | tokens | `5a2b7c5708` (#62000) removes `op_precedence` | `tests/conformance/tools/tokens.jl` | harness |

Each row was classified from the drift output and one `diff`, with no expectation rewritten. The
"Verne" column is a first guess from the file names; triage would confirm it with a `git grep`.

## 1.14.0-rc1 → 1.15.0-DEV.1397 (the nightly, the warning of what comes next)

| What differs | Where | 1.14.0-rc1 | nightly | Upstream | Verne | Class |
|---|---|---|---|---|---|---|
| A diagnostic's range | `parse.errors.module_without_name` (`.tree`, `.green`) | `error 8 10 Invalid module name` | `error 7 10 Invalid module name` | `09686370da` (#65902, "Reject reserved words as module names after a newline": the name is looked for past newlines, `JuliaSyntax/src/julia/parser.jl:2164`) | `parser` diagnostics | intended |
| `sin`, `cos`, `tan` by 1 ulp | `research/probes/fidelity/libm.jl`: 6,370, 6,372 and 7,181 of 200,000 inputs; no other of the 18 functions | rc1 bits | nightly bits | `06c1d18d3c` (#63544, "Simplify, speed up, and make more accurate our trig": a branchless table kernel, `special/pi_remainders.jl`) | math in the prelude (RFC 08 §2) | intended |
| `hash`/`objectid` of a type declared in `Main`, so `Dict{P,…}` order | `probes/typehash.jl`, `probes/dicts.jl` | e.g. `objectid(P) = 3736492431` | `3928572488` | `8dda794eec` (#65077, "types: Seed TypeName hashes from the module's hash"): the seed is `module->hash`, not the random `build_id.lo` (`src/datatype.c:85`). `typehash_model.py` reproduces both sides (follow-up item 2) | `types` store, `hash` | intended (was "build" in the seed) |
| `objectid` of a `Float64` value | `probes/typehash.jl` (`1.5`) | `10457894881901740847` | `10457894883077102208` | `8dda794eec` (#65077): `Float64` is declared in `boot.jl`, so its type hash changes, and an instance's `objectid` mixes it in (`src/builtins.c:575`) | `hash` | intended (was "build") |
| An `IdDict`'s order | `probes/dicts.jl` | `:b, "a", 1` | `:b, 1, "a"` | not the keys' hashes, which agree on both (a `Symbol`, a `String`, and an `Int` whose type `jl_init_types` makes; `typehash_model.py`), but the table: `904bb13225` (#65132, an `IdDict` allocates its table on first insertion) or `73c2395747` (#65119, the runtime's tables grow at half full). Not bisected | — | intended |
| The first `gensym` number | `probes/closures.jl` | `##4241` | `##4240` | one counter per process, advanced by Base's loading (`src/symbol.c`) | `lower` hygiene names (M12) | history |
| `Meta.@lower` of a closure names the helper | `probes/closures.jl` | `Base.JuliaLowering.eval_closure_type` | `Core.eval_closure_type` | `d753633bdd` (#65273, "lowering: reference closure runtime support functions by name in Core") | — (printing `Expr`, M12) | intended |

Unchanged between rc1 and the nightly: the 432 other expectations, `x^n` on 10^6 inputs
(`reviews/08/pow_*`), closure names, `Dict` order with `String`, `Int`, `Symbol` and tuple keys, the
`sum`/`prod` values, and `hash` of numbers and strings.

## Upstream bugs the pin carries (from Verne's issues)

Each has a reproducer that exits 0 when Julia is right, and all but one a fix, one commit per bug on
the Julia clone's branch `verne/1.14-patches` (1.14.0-rc1.10). Rerun by the follow-up (item 6), each
reproducer under rc1 and under that build: every one shows the bug on rc1, and every one with a fix
passes on the patched build. Nothing is filed upstream yet: the user sends them as one batch (#245).

| Issue | What 1.14.0-rc1 does | Since | Fix | Class |
|---|---|---|---|---|
| #370 | a `'` after `x'ᵀ` starts a character literal | regression | on `verne/1.14-patches` | upstream bug |
| #537 | a file that starts with `)` throws an `AssertionError` | regression | on `verne/1.14-patches` | upstream bug |
| #776 (trace) | error messages print `Core.TypeEgal{T}` | regression (#62001) | on `verne/1.14-patches`; `typeof.(Int[])` under `--compile=min` still gives `Core.TypeEgal{Int64}[]` (RFC 06's follow-up) | upstream bug |
| #598 | `<:` not transitive through `Type{T}`'s kind cover | regression | on `verne/1.14-patches` | upstream bug |
| #47 | a `'` after a closing string quote starts a character literal | older | on `verne/1.14-patches` | upstream bug |
| #189 | `parse(BigInt, "--5")` is `5` | older | on `verne/1.14-patches` | upstream bug |
| #775 | the error for a type with no constructors contradicts itself | error text | on `verne/1.14-patches` | upstream bug |
| #773 | a `MethodError` prints raw world ages | error text | on `verne/1.14-patches`, which keeps `@world(…)`, so quick fix 10's renaming relation is still needed | upstream, compared up to renaming (quick fix 10) |
| #540 | `<:` unsound on tuples that repeat a `Union` | older | on `verne/1.14-patches` | upstream bug |
| #579 | `<:` doesn't split a `Vararg` by length | incomplete, not wrong | on `verne/1.14-patches`, after #540's | upstream bug |
| #776 (field) | a failed conversion in a constructor doesn't name the field | enhancement | none: settled upstream | upstream, declared |
| — | `x^n` (`pow_body(::Float64, ::Integer)`) is not correctly rounded on about a quarter of inputs, because LLVM leaves the final `muladd` unfused (`reviews/08/pow_model.py`; RFC 08's review) | unchanged on the nightly (10^6 inputs) | none | upstream bug candidate, not reported |

They belong in the ledger: each is behaviour Verne either copies or declares, and each can change at
a bump without any expectation in the corpus noticing.
