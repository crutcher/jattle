# verne: Julia's pipeline

Verne's own layers: Julia source through lexing, parsing, the AST and lowering to IR, then types,
dispatch and the interpreter, and `verne FILE` on top. A verne crate may depend on any group. Their
order of dependence isn't the pipeline's (`lower` runs code through `eval`), so the directory stays
flat; `tools/python/group_check.py` checks only that no other group depends on it.

| Crate | What it is |
|---|---|
| [lexer](lexer) | Julia source to tokens, as JuliaSyntax's `Tokenize` cuts it. |
| [syntax](syntax) | Tokens to JuliaSyntax's lossless green tree. |
| [ast](ast) | The green tree to Julia's `Expr`. |
| [lower](lower) | `Expr` to lowered code, in JuliaLowering's order: desugaring, scopes, linearizing. |
| [ir](ir) | Lowered code: Julia's untyped `CodeInfo`, and the linear form lowering builds. |
| [base](base) | The values the interpreter holds, its exceptions and its outcomes. |
| [types](types) | Julia's types: the store of type nodes, subtyping, `typeof`, specificity. |
| [dispatch](dispatch) | Julia 1.14's method tables and multiple dispatch. |
| [eval](eval) | The interpreter: builtins, and running lowered code. |
| [cli](cli) | `verne FILE`: parse, lower and run a file, and report as `julia FILE` does. |
