# lower: lowering, from ast's Expr toward ir's CodeInfo

Lowering in JuliaLowering's order (#24, #102): desugaring to a small core, then scope resolution
(#334), then linearizing to [`ir`](../ir)'s `CodeInfo` (#335). The first stage is here:
`desugar(e)` gives [`ast`](../ast)'s `Expr` as the core tree that scope resolution reads, and
`desugar_first(src)` parses a program and desugars its first statement, for tests and drivers.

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
| `let_in kind x v body` | `let x = v`: a hard block whose local `x` starts as `v`, evaluated outside it; one block per binding, the first outermost |
| `let_new kind x body` | `let x`: the same, with `x` undefined |
| `loop_for x it body` | `for x = it`: the body a neutral block with `x` local; with several specs, one loop each, and each outer variable copied into the innermost body (a neutral `let_in`), as flisp's `expand-for` does |
| `bad` | what no parse gives: `local (a, b) = 1` (a tuple's destructuring, which M5 doesn't have) |

`desugar` recurses over spines with fuel (`dsg n`), as `eval` does: each helper takes `dsg` one level
down, so that only `dsg` recurses, and the fuel (2^60) is more than any expression's size.

## How it is checked

- **Proofs:** `desugar` is proved equal to `specs.desugar`. Its functions recurse mutually, measured
  by (64 × level + rank) × 2^64 plus a list's length (`proofs/Invariants.antt`). The pops are proved
  in `proofs/Desugar.antt`, with `facts`' `pop-rev`. Eight planted bugs were refused: a hard `while`,
  a neutral `let`, no copy of an outer `for` variable, `local` and `global` swapped, `+=`'s operator
  kept with its `=`, `let` dropped, a keyword argument's name as a variable, and an empty `let` with no
  block.
- **Tests:** `src/tests.rt` parses programs (through `desugar_first`, outside `#[cfg(test)]` so that
  its proof can be answered) and checks their cores: compound assignment, `let`'s
  blocks (with and without values, and with none), `for`'s copies, declarations, `while`, and a
  keyword argument.
- **Not checked yet:** against Julia. Scope resolution's difftest (#334) will compare which names are
  local and global with Julia's own lowering.

## Pitfalls

- **`local a, b = 1` is a tuple's destructuring,** `local (a, b) = 1`, not two declarations. A test
  assumed otherwise.
