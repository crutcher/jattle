# ast: Julia's Expr from the green tree

`to_expr(src, nodes)` reads a parse's green tree (`syntax`'s nodes in postorder, over its source) as
the abstract tree Julia's `Expr` is: JuliaSyntax's `node_to_expr`, for M4's subset (#284). The
interpreter of M4 (#286) evaluates it, and M5's lowering will take it as input.

**Use it when** you need the meaning of a parse rather than its bytes: heads with their arguments in
Julia's order, symbols, and literal values.

**Not for** the bytes of a parse (use `syntax`'s nodes), or for heads outside M4's subset yet: they
come out as their green head over their arguments, which may not be Julia's form (#284 lists them).

## Modules

| Module | What it holds |
|---|---|
| `lib` | `Expr` (a literal, a symbol, a head, or an application `App(f, a)`), `Lit` (an integer's or a float's sign and exact magnitude, or a `Bool`), `Entry`, and `to_expr`, proved equal to `specs.to_expr`. |

## Specs

| File | What it defines |
|---|---|
| [`Lib.antt`](specs/Lib.antt) | `Expr` as an application spine (a node is its head applied to its arguments one at a time: AnTT's data types can't hold a `List Expr`), `size` (its nodes: a measure for recursion over it), `node`, `apply`, `leaf_expr`, `inner_expr`, and the stack machine `take_args`, `step`, `entries`, `to_expr`. |

The conversion is a stack machine over the postorder: each subtree leaves an entry (its `Expr`, or
none for trivia, and its size in green nodes), and an inner node takes the entries its `descendants`
cover. The rules for M4: an infix call puts its operator first; parentheses give what they hold; a
number's leaf may start with its sign, which JuliaSyntax glues on (`-1`); hex, octal and binary
integers are literals with their base; `true` and `false` are `Bool` literals; a `TOMBSTONE` node
isn't in the tree, and its children belong to its parent, as in `(a; b)`; in a call written `f(...)`
(the PREFIX_CALL flag), an `=` argument after the callee is a keyword argument, `(kw x v)`, in
parentheses too (#307; `kw` is an `Expr` of its own, as no green node is one), and a trailing
`parameters` argument moves to second place, its `=` children `kw` (#327); any other node is its
green head over its arguments in order. Unlike JuliaSyntax, an integer wider than 64 bits stays a
literal with its exact value, where Julia makes it a `@int128_str`, `@uint128_str` or `@big_str`
macro call (#293). A literal keeps its
exact value; rounding a float is the evaluator's.

## How it is checked

- **Proofs:** `to_expr` returns exactly `specs.to_expr`, given that the leaves fit in the source
  (every parse's do, #282). Total. `proofs/Stack.antt` relates the `Vec` stacks to the spec's lists
  (`pop-rev`, `snoc-rev`). Eight planted bugs were refused when it was written.
- **The differential test:** [`tools/difftest.py`](../../tools/difftest.py) `ast` runs
  [`driver`](driver) on M4 expressions (`m4expr`: numbers with and without signs, names, `true`,
  `false`, `nothing`, arithmetic, comparisons and their chains, `!`, `&&`, `||`, parentheses, calls,
  assignment, statements), and compares each `Expr` with JuliaSyntax's `parseall(Expr, ...)` as an
  S-expression. Presubmit runs it when this crate or the difftest tools change.

## Pitfalls

- **Several parameters blocks don't nest yet.** One trailing `parameters` moves second, `kw` inside;
  JuliaSyntax nests a second into the first (its frankentuples), which isn't done.

- **A literal's text includes its sign.** The first run of the differential test found that `-1`
  read as 0, here and in `syntax`'s `float_check` (#294). Read a number past `sign_width`.
