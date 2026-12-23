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

*Brought level with the bug tracker, #245, on 2026-12-23 at 22:18 UTC. #245 is where the status lives: read it
there, and this table for what each bug means to the pin.* Each row but #926 was rerun with its reproducer, on
1.13.5, rc1, the nightly and the patched build of the day, 1.14.0-rc1.12 (`out/catchup.txt`). Every one shows its
bug on rc1 and on the nightly. Nothing is filed upstream yet: the maintainer sends them as
one batch.

**Fix**, as of that date:
- **ready:** passed Julia's full tests together with the others marked so, on the branch `verne/1.14-patches`;
- **being reworked:** the first fix passed the tests, and a review then withdrew it. The builds made so far
  still carry it, so on those three bugs the patched build is no reference;
- **being tested:** written, and the full tests are still to run. Of these, 1.14.0-rc1.12 has only #917's;
- **being written**, or **none** yet.

**Verne** says what Verne does: copies Julia, differs on purpose (with its ADR 0001 case), or hasn't reached
the feature.

| Issue | What 1.14.0-rc1 does | Since | Fix | Verne | Class |
|---|---|---|---|---|---|
| #540 | `<:` is unsound on tuples that repeat a `Union` | older | being reworked: slow on nested types, and turns a few correct `true`s into `false` | differs, case 0004 | upstream bug |
| #579 | `<:` doesn't split a `Vararg` by length | incomplete, not wrong | being reworked, after #540's | differs, case 0005 | upstream bug |
| #598 | `<:` isn't transitive through `Type{T}`'s kind cover | regression | being reworked: exponential in the tuple's length | differs, case 0006 | upstream bug |
| #915 | `<:` misses a subtype when a variable leaves scope while a bound is met with it | regression (JuliaLang/julia#61940) | ready, but only with #926's: alone, it gives a wrong `true` on a few queries where rc1 says `false`. The patched builds have it alone | not reached: `where` types are M9 | upstream bug |
| #926 | `<:` ignores a bound between two type variables, so dispatch can run a method whose `where` clause is false | older; #915 hides it for some queries | none | not reached: M9 | upstream bug |
| #47 | a `'` after a closing string quote starts a character literal | older | ready | differs, case 0002 | upstream bug |
| #370 | a `'` after `x'ᵀ` starts a character literal | regression | ready | differs, case 0003 | upstream bug |
| #537 | a file that starts with `)` or `]` throws an `AssertionError` | regression | ready | **differs, with no case:** it reports the `ParseError` (`crates/verne/cli/README.md:93` at `1bde1a2`), and `tools/python/adr_cases.py` has no row for it | upstream bug |
| #776 (trace) | signatures in errors and traces print `Core.TypeEgal{T}` | regression (#62001) | ready. `typeof.(Int[])` under `--compile=min` still gives `Core.TypeEgal{Int64}[]`, which is 1.14's design (RFC 06's follow-up) | copies | upstream, error text: upstream may keep it |
| #916 | `convert`'s error prints it too (found by RFC 06's follow-up) | regression (#62001) | ready, in #776's commit | copies | upstream, error text: upstream may keep it |
| #776 (field) | a failed conversion in a constructor doesn't name the field | enhancement | none: settled upstream | declared | upstream, declared |
| #775 | the error for a type with no constructors contradicts itself | error text | ready | copies | upstream bug |
| #773 | a `MethodError` prints raw world ages | error text | ready. It keeps `@world(…)`, so #956's renaming relation (quick fix 10) is still needed | prints the plain name; to print `@world(…)` it first needs world ranges for type bindings, since `new_type` doesn't advance the world (#956) | upstream, compared up to renaming (#956) |
| #918 | broadcasting with a type as an argument infers the wrong element type: `S.(Int, [1, 2])` throws for `struct S{T}; t::T; x::Int; end`, and `tuple.(Int, Int[])` is a `Vector{Any}` | regression (#62001) | being tested, in two changes. The second, for an array of types, changes a result that one of Julia's tests pins | not reached: broadcasting. RFC 06 says what `infer` does | upstream bug |
| #930 | a type parameter bound from a type-valued field or element depends on whether the call was inferred | regression | none here: JuliaLang/julia#64829, open, fixes most of it | not reached: M9 | upstream bug |
| #944 | a method called with a type can run with type parameters that break its `where` clause | regression, cause not traced | none | not reached: `where` in methods is M9 | upstream bug |
| #936 | closures made in a loop return old values of a variable from outside it | regression | being written | not reached: M7's closures | upstream bug |
| #937 | a labelled `break` that skips an assignment is ignored when a closure captures the variable | new syntax in 1.14 | being tested | not reached: M7's closures | upstream bug |
| #951 | a closure in the value of a labelled `break` throws a wrong `UndefVarError` | new syntax in 1.14 | being tested | not reached: M7's closures | upstream bug |
| #961 | with the older lowerer (`JULIA_USE_FLISP_LOWERING=1`), `continue` with a label is a syntax error in a macro; the default lowerer is right | new syntax in 1.14 | none | not reached: M12's macros. The reference runs the default lowerer | upstream bug |
| #939 | a macro that declares a global and assigns to it is rejected inside a function | regression | being written | not reached: M12's macros | upstream bug |
| #189 | `parse(BigInt, "--5")` is `5` | older | ready | no program reaches it: no `parse` to call. `BigInt::from_text`'s spec **differs, with no case:** it rejects the second sign (RFC 09 has the row; #963) | upstream bug |
| #917 | `x^n` (`pow_body(::Float64, ::Integer)`) isn't the nearest `Float64` on about a quarter of inputs, since LLVM leaves the final `muladd` unfused (`pow_model.py`; RFC 08's review found it) | right in 1.10 and 1.11, wrong again since 1.12, on x86-64 (JuliaLang/julia#56312, closed) | being tested | not reached: #793, which copies or declares it | upstream bug |

They belong in the ledger: each is behaviour Verne either copies or declares, and each can change at
a bump without any expectation in the corpus noticing.

- **What a patched reference would move in the corpus:** on main's 462 programs, the patched build changes 6
  expectations: five for #776's text and one for #775's (`out/catchup.txt`).
- **Follow-up: #537 and #189 have no ADR 0001 case.** Verne's `ParseError`, and the one sign `BigInt::from_text`
  takes, are deliberate differences, which ADR 0001 asks to be written down: a case file, a row in
  `tools/python/adr_cases.py`, and the places that cite it. #963 (quick fix 17) lists them for each.
- **A candidate, not filed:** `x^n` at `n = -1` differs from the literal `x^-1` in the last bit, on 247 of 10^6 random
  bit patterns ([`pow-inv.md`](pow-inv.md)). The Julia patches work has it beside #917.
