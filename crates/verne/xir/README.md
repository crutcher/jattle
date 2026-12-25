# xir: the compiler stage's IR

The IR of Verne's compiler stage (RFC 13, epic #1690, design A): a parallel IR that starts as
[`ir`](../ir)'s `CodeInfo` and grows statement kinds of its own. `XStmt::Julia(s)` holds every
statement lowering makes, as it is; a kind of the stage's own (the first, `tail_call`, #1696) is a
constructor of `XStmt` only, so `ir`, lowering and `ir_parity` never see one, and lowering stays a
faithful port of Julia's by type. `embed` brings lowering's `CodeInfo` in, and `erase` takes code back
to `CodeInfo`, keeping each statement's Julia meaning: the pair Julia's `inflate_ir` and
`replace_code_newstyle!` are for `IRCode` (`Compiler/src/ssair/legacy.jl`). It sits below
[`eval`](../eval), which will run `XCode` (#1692, #1693); the passes that rewrite or mark it, which
need eval, will live in a crate above (#1695). Nothing uses it yet. The design note is on #1691.

**Use it when** you hold code between lowering and an evaluator: a pass's input or output, or a
method body that an evaluator runs.

**Not for** lowering's output as Julia shows it (`code_lowered` shows `ir`'s `CodeInfo`, never a
pass's), or for the labelled linear form, which is `ir::linear`'s.

## What it offers

| Item | What it is |
|---|---|
| `XStmt` | A statement of the stage's IR (`specs.XStmt`): `Julia(Stmt)`, a statement as lowering made it. `Show` shows it as `ir` does. |
| `XCode` | The stage's code (`specs.XCode`): `code: Vec<XStmt>`, and `CodeInfo`'s other fields as they are (`slotnames`, `nargs`, `isva`, `site`). |
| `embed(ci)` | `CodeInfo` into the stage's IR, equal to `specs.embed`: each statement as `Julia`, the other fields moved. Linear, and copies no statement. |
| `erase(x)` | Back to `CodeInfo`, equal to `specs.erase`: each statement as its Julia meaning (`erase_stmt`), the other fields moved. |

The specs (`specs/Lib.antt`) also define the Julia subset (`is_julia`, `julia_code`, `julia_only`:
no kind of the stage's own) and `well_formed x`, which is `ir.well_formed (erase x)`: `ir`'s checks,
dominance included, on the erased code, so no match on `Stmt` is copied here. A new kind adds its own
condition beside it.

### Exported lemmas (`lemmas/Embed.antt`, #1691)

`Rattle.xir.specs.Lemmas.Embed`, for eval's delegation (#1692) and the passes' proofs.

| Lemma | Says |
|---|---|
| `erase-embed` | `erase (embed c) ≡ c`, for every `CodeInfo`: `erase` is `embed`'s left inverse (`erase-embed-code` on the statements). |
| `embed-injective` | `embed a ≡ embed b → a ≡ b`. |
| `embed-erase` | On the Julia subset, `embed (erase x) ≡ x` (`embed-erase-code` on the statements). |
| `embed-julia_only` | `embed`'s image is in the Julia subset (`embed-julia_code`). |
| `embed-length`, `embed-at` | `embed` keeps the length, and statement `i` of the embedded code is `at_map julia` of statement `i`. |
| `erase-length`, `erase-at` | The same for `erase`, with `at_map erase_stmt`. |
| `embed-well_formed` | `well_formed (embed c) ≡ ir.well_formed c`: `embed` keeps well-formedness, both ways. |

## How it is checked

- **Proofs:** `embed` and `erase` are proved equal to their specs (their loops' invariants in
  `proofs/Invariants.antt`, the rest by the tactic), and the lemmas above are proved for every code.
  Both functions end and never panic.
- **Tests:** `src/tests.rt` (`bazel test //crates/verne/xir:xir_test`) runs a method's hand-built
  code (a branch, slots, a vararg, a site) through `embed` and `erase` and gets it back field by field,
  with `well_formed`'s verdict kept; and checks that `embed` puts each statement in place as `Julia`.
- **Laws:** [`laws`](laws) checks the round trip on lowering's output: every top-level statement of
  the run corpus with its method bodies, and 2000 generated programs.
- **Against Julia** (#1905): `tools/python/difftest.py ir`'s `xcode` takes Julia 1.14's own lowered
  code, as `ir` reads it ([`ir/driver`](../ir/driver)), through `embed` and `erase`, and checks that its
  arguments, slots, statements and `well_formed`'s verdict come back unchanged.
- **Not checked:** nothing runs `XCode` yet; eval's agreement on it is #1692.

## Pitfalls

None recorded yet.
