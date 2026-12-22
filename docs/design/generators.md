# Program generators as trees

#746 asked whether verne's program generators and analysis tools could share a tree form with
templates, instead of building Julia source by concatenating strings. This note records what was
decided and the plan. The survey is on #746.

## Why

- **The generators re-encode the grammar.** `tools/python/difftest.py` has 52 `gen_*` functions.
  About 530 of their lines build Julia programs as bytes. The expression grammar is written out five
  times, and the statement grammar three.
- **Their bugs are syntactic, and found late:**
  - nine workaround comments for hazards (`++`, `||`, `&(` read as `ccall`, `<|`, named tuples);
  - an unparenthesized `||` that stalled a run for about 2.5 hours (spill 034);
  - a promise in a docstring ("no call recurses") that the program text couldn't keep
    (recursion through a redefinition, #753).
- **Two helpers re-scan the bytes they just built,** to recover structure a tree would keep.

## What Julia offers

Julia 1.14 has no interchange format for its AST or IR:
- `Expr` prints and reparses for almost everything the generators make.
- JuliaSyntax's `SyntaxNode` prints an S-expression (with each leaf's kind on request), but has no
  reader and no unparser.
- Lowered IR has display forms only. JuliaLowering, the default lowerer in 1.14, prints golden IR in
  its tests; there, a method that fills defaults calls `slot₁/#self#(called)`, the recursion contract
  #745 keeps.

## The decisions (#746)

1. **The shared form is JuliaSyntax's `SyntaxNode` S-expression, with each leaf's kind.** It keeps
   the surface distinctions programs depend on: `?`, juxtaposition, infix and prefix calls (`call-i`,
   `call-pre`), `=` versus `kw`. It has no trivia and no parentheses, so a printer owns them. It is
   the form the conformance `.tree` files already use. The `Expr` S-expression (`ast.jl`'s `sx`) stays
   for ast's difftest.
2. **The printer draws its layout** (spacing, `;` or a newline, optional parentheses) from the
   generator's choice stream, so the lexical variety the generators give today survives.

## The layers (T1, #240)

1. **`tools/python/jtree.py` (#747):** `Node` and `Leaf`, and the one-node-per-line text form, read
   and written.
   - Indentation gives the structure, so the reader takes off exactly as many `)` as close after each
     line. That makes leaves with spaces or parentheses (`var"a b"`) unambiguous, which the one-line
     form isn't.
   - Every conformance `.tree` file round-trips byte for byte.
2. **A source printer (#748),** with JuliaSyntax's precedences, and a **round-trip difftest**: a
   generated tree is printed with drawn layout, JuliaSyntax parses it (a `tree` operation in the
   syntax oracle), and its S-expression must equal the tree's.
   What the round trip found, each now a rule in `jtree.source` and a unit test:
   - **The tree records some layout:** `;` between statements (`toplevel-;`), a tuple's brackets
     (`tuple-p`, and `tuple-p-,` for `(a,)`), and a function's short form (`function-=`). The
     generator chooses those as part of the tree. Spacing and needless brackets are free to draw.
   - **`-1` is a literal, but `-(1)` and `- 1` are calls.** A prefix call on a number is printed
     `-(1)`.
   - **A prefix call on a tuple has no source:** `-(a, b)` is a call and `- (a, b)` an error. The
     printer refuses that tree, and generators must not make it.
   - **Precedence:**
     - Julia's order is plus, times, rational, bit shift, power. `8 % 4 >> y` is `8 % (4 >> y)`.
     - A prefix call and juxtaposition bind looser than `^` (`-x ^ 2`, `4y ^ 2`).
     - `+`, `*` and `:` chain (`(call-i a + b c)`), so a chain's own left operand is bracketed.
     - A comparison's operand that is a comparison is bracketed, or it would chain.
   - **Hazards in the text:** a range in a `?` branch must be bracketed (`a ? (x : y) : b`).
     Unspaced operators can lex as one (`a--b`). An operand that starts with `(` after a prefix
     operator reads as a call (`!(2,) ^ y`).

3. **Templates (#749):** S-expression text with holes (`(call-i ?a + ?b)`), filled by draws. Typed
   holes let a generator track what it builds, such as a call graph or argument types.
4. **The generators move,** largest first: #750 (`gen_m5_run_program`), #751 (`gen_m4_program`) and
   #752 (`gen_def_run_program`). Each changes its seed's cases, which is expected (spill 025).

Later:
- a `.tree` reader in verne's syntax matchers (#69, #70 need one);
- an IR oracle operation returning `print_ir` text, when #353 or #745 needs one.
