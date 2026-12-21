# lower: lowering, from ast's Expr toward ir's CodeInfo

Lowering in JuliaLowering's order (#24, #102): desugaring to a small core, then scope resolution
(#334), then linearizing to [`ir`](../ir)'s `CodeInfo` (#335). The first two stages are here:
- `desugar(e)` gives [`ast`](../ast)'s `Expr` as the core tree that scope resolution reads, and
  `desugar_first(src)` parses a program and desugars its first statement, for tests and drivers;
- `scopes::resolve(known, core)` resolves one top-level expression as Julia 1.14 does in a file:
  its tree with each name bound (`Res`), each binding id's name, the names it warns about, and its
  first lowering error.

**Use it when** you need a program's meaning past its syntax: what declares and assigns which
names, and where scope blocks are.

**Not for** the syntax tree's own shape (use `ast`), or for running code (use `eval`).

## The core tree

`Core` (`specs/Desugar.antt`) keeps `Expr`'s spine (a head applied to its arguments) for everything
that scopes don't care about. It adds forms for what they do care about:

| Form | From |
|---|---|
| `ref x` | a name read (`Expr`'s `sym`) |
| `quoted k` | a keyword argument's name, which isn't a variable |
| `assign x v` | `x = v`, and `x op= v` as `x = op(x, v)` |
| `decl_local x`, `decl_global x` | `local x` and `global x`; `local x = v` is a declaration then an assignment (`seq`) |
| `scope kind body` | a scope block: `while`'s body (neutral), an empty `let` (hard) |
| `let_in kind x v body` | `let x = v`: a hard block whose own local `x` (a `local-def`) starts as `v`, evaluated outside it; one block per binding, the first outermost. `let x` is a hard block declaring `local x`, as flisp makes it |
| `loop_for it each`, `next_elem x` | `for`: the iterator, and what each iteration runs. As flisp's `expand-for` nests it, each outer iteration is a neutral block that declares its variable, takes the element (`next_elem`), and holds the next loop; the innermost copies each outer variable first (a neutral `let_in` each), the last of them holding the loop's variable and the body |
| `bad` | what no parse gives: `local (a, b) = 1` (a tuple's destructuring, which M5 doesn't have) |

`desugar` recurses over spines with fuel (`dsg n`), as `eval` does: each helper takes `dsg` one level
down, so that only `dsg` recurses, and the fuel (2^60) is more than any expression's size.

## Scope resolution

`specs/Scopes.antt`, following #334's survey, redone for Julia 1.14 (JuliaLowering's scope rules, #366). A block's
names are bound when it is entered (`open_block`), from what it declares and assigns directly
(`direct`; a nested block's are its own):
- its `local`s, then its own variable (`local-def`: a `let`'s, a `for` copy's) are new locals; a
  name in both is two locals, and the `local` is found first;
- its `global`s are globals, checked from the last: E1 if the block has the name local, E2 if an
  enclosing block does;
- a name it only assigns is, at the top, a global (`implicit`); below, the local or explicit global
  an enclosing block has (the top scope's globals don't count: flisp's `exclude-top-level-globals`);
  or else a new local, which warns in a neutral block that no hard block encloses when a global of
  that name exists (one of `known`, or one the top scope assigns).

A name read is its innermost binding, or a global. Binding ids are the order the locals were made.

## How it is checked

- **Proofs:** `desugar` and `scopes::resolve` are proved equal to their specs. Its functions recurse mutually, measured
  by (64 × level + rank) × 2^64 plus a list's length (`proofs/Invariants.antt`). The pops are proved
  in `proofs/Desugar.antt`, with `facts`' `pop-rev`. Eight planted bugs were refused: a hard `while`,
  a neutral `let`, no copy of an outer `for` variable, `local` and `global` swapped, `+=`'s operator
  kept with its `=`, `let` dropped, a keyword argument's name as a variable, and an empty `let` with no
  block.
- **Tests:** `src/tests.rt` parses programs (through `desugar_first`, outside `#[cfg(test)]` so that
  its proof can be answered) and checks their cores: compound assignment, `let`'s
  blocks (with and without values, and with none), `for`'s copies, declarations, `while`, and a
  keyword argument.
- **Scope resolution, planted bugs:** seventeen were refused, among them E1 and E2 swapped, the
  warning without its lookup, the top scope's assignments as declared globals, a neutral block's
  hardness forgotten, the top scope's globals counted, the environment not restored, `local-def`s
  found before `local`s, and globals checked from the first.
- **The differential test:** [`tools/difftest.py`](../../tools/difftest.py) `lower` runs
  [`driver`](driver) on one top-level expression with some of `x`, `y`, `z`, `i` already globals
  (`scopetle`: assignments, `+=`, reads, `local` and `global` with and without values, `let`, `for`
  with one or two specs, `while false`, `if`, `begin`, nested), and compares its locals, warnings and
  error with Julia's ([`tools/difftest/lower.jl`](../../tools/difftest/lower.jl)): the locals from
  `Meta.lower`'s slots (a `#k#x` rename counts as `x`), the warnings and the error from
  `include_string` in a module with those globals. 12,000 cases over three seeds agree; about 2% warn,
  2% are E1 and 0.6% E2. Warnings are compared sorted: their order is #340's.

## Pitfalls

- **flisp's block structure decides counts, not just bindings.** A `for` with two specs copies the
  outer variable into the innermost iteration's block, which also holds the loop's variable; a
  `local-def` and a `local` of one name are two locals. The difftest found each; read
  `expand-let`, `expand-for` and `resolve-scopes` before changing the core tree.

- **`local a, b = 1` is a tuple's destructuring,** `local (a, b) = 1`, not two declarations. A test
  assumed otherwise.
