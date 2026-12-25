# verne: Julia's pipeline

Verne's own layers: Julia source through lexing, parsing, the AST and lowering to IR, then types,
dispatch and the interpreter, and `verne FILE` on top. A verne crate may depend on any group. Their
order of dependence isn't the pipeline's (`lower` runs code through `eval`), so the directory stays
flat; `tools/typescript/src/group_check.ts` checks only that no other group depends on it.

| Crate | What it gives |
|---|---|
| [lexer](lexer) | Julia source to tokens, as JuliaSyntax's `Tokenize` cuts it. Its lemmas, `lemmas/`: Lemmas about scanning, UTF-8, the token stack, and literal classes. Exported as `Rattle.lexer.specs.Lemmas.*`. |
| [syntax](syntax) | Tokens to JuliaSyntax's lossless green tree. Its lemmas, `lemmas/`: Lemmas about the parser's token classes and its model of the stream. Exported as `Rattle.syntax.specs.Lemmas.*`. |
| [syntax_matchers](syntax/matchers) | `expect` for `syntax`: `lex` gives tokens with their text, matched by `tok`/`kind_is`/`text_is` and `tokens_are!`; `green_of` gives the parser's tree as Julia's green text, matched by `tree_is`, whose failure shows the smallest subtree that differs; kind and head names in Verne and Julia. The lexer's and parser's unit tests live there. |
| [syntax_treeform](syntax_treeform) | The parser's tree in the `.tree` form (#755): `project` gives what JuliaSyntax's `SyntaxNode` shows of the green tree, as a `treeform::Tree` (trivia gone, heads with their flags, leaves their text, literals not yet read), proved equal to its spec; `head_text` writes a head with its flags' suffixes. |
| [ast](ast) | The green tree to Julia's `Expr`. Its lemmas, `lemmas/`: Spines (`Spine`): `spine` takes an `Expr` apart into its head and arguments, `apply` puts it back, and each argument is smaller, so a pass recurses over arguments as a list (#348). Exported as `Rattle.ast.specs.Lemmas.*`. |
| [lower](lower) | `Expr` to lowered code, in JuliaLowering's order: desugaring, scopes, linearizing. |
| [lower_testing](lower/testing) | `lower`'s testing subcrate: generators of Julia programs (`expr`, `statement`, `program`) for its property tests, total by their depth. |
| [ir](ir) | Lowered code: Julia's untyped `CodeInfo`, and the linear form lowering builds. |
| [xir](xir) | The compiler stage's IR (RFC 13, #1690): `XStmt` (a Julia statement as `Julia`, and later kinds of the stage's own), `XCode`, and `embed`/`erase` from and to `ir`'s `CodeInfo`, proved inverse on the Julia subset. Its lemmas, `lemmas/`: `erase (embed c) ≡ c`, places kept, well-formedness kept. Exported as `Rattle.xir.specs.Lemmas.*`. Its [`laws`](xir/laws) check the round trip on the run corpus's lowered code and on generated programs. |
| [base](base) | The values the interpreter holds, its exceptions and its outcomes. |
| [base_testing](base/testing) | `base`'s testing subcrate: matchers on an `Outcome` (`throws(kind)`, `throws_that`, `thrown`, `returns`), for every check form, `prove_that!` included. |
| [types](types) | Julia's types, Stage A (#25): a store that interns type nodes to handles, so that a store never holds two equal nodes (#354). Later: normalization, the subtype relation, the flags. |
| [types_testing](types/testing) | `types`' testing subcrate: the store's helpers (`put`, `tuple`, `tup`, `union`, `handle`), each returning `Err` in place of asserting, and `TypesEnv::check_types`, a runner whose body is handed a store and the builtins. |
| [dispatch](dispatch) | Method tables and dispatch (#640, M7): the entry a call runs, by Julia 1.14's rule; `NoMethod`; `Ambiguous`. A leaf cache of its answers, by the call's type and world, proved to give what the search gives (#352). |
| [dispatch_bench](dispatch/bench) | A program that times a call's dispatch with the leaf cache and without, with [`bench`](../rattle/bench). |
| [eval](eval) | The interpreter: builtins, and running lowered code. |
| [limits](limits) | Verne's own resource limits (RFC 12): one record (parse depth, type nesting, call depth, fuel, stack), a profile per target (`cli`, `difftest`, `testing`), each proved to fit its stack; hidden from Julia. |
| [cli](cli) | `verne FILE`: parse, lower and run a file, and report as `julia FILE` does. |
