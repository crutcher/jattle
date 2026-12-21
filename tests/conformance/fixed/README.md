# Fixed: where Jattle's lexer deliberately differs from Julia

Each `.jl` file here holds inputs on which Julia (1.14, the reference) has a bug that Jattle fixes, under
[ADR 0001](../../../adr/0001-fix-proven-julia-bugs/README.md). Its `.tokens` file is written by
hand, in the same format as `lex/` (a name, a length, and the precedence an operator carries), and
says what Jattle gives instead. `regenerate.sh` doesn't
rewrite these files. It says when Julia starts to agree with one, so that its case can be closed.

| File | Case | Issue |
|---|---|---|
| `prime_after_closer.jl` | [0002](../../../adr/0001-fix-proven-julia-bugs/0002-prime-after-closing-delimiter.md) | #47 |
| `prime_after_suffixed_prime.jl` | [0003](../../../adr/0001-fix-proven-julia-bugs/0003-prime-after-suffixed-prime.md) | #370 |
