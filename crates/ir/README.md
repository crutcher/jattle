# ir: Jattle's IR, Julia's untyped lowered CodeInfo

The form that M5's lowering produces and its interpreter runs (#333, under #24). As #102's spike
chose, it is a model of Julia's untyped lowered `CodeInfo`: a flat list of statements, 1-based,
where statement *i* defines `SSAValue(i)`; jumps to statement indices; slots for arguments and
locals; and atomic operands only. `IRCode` (Phi nodes, basic blocks, types) is a later form.

**Use it when** you build, check or run lowered code: `CodeInfo` and its parts, and
`well_formed(ci)`.

**Not for** the syntax tree, which is [`ast`](../ast)'s `Expr`, or values, which are
[`base`](../base)'s.

## What it offers

| Item | What it is |
|---|---|
| `Operand` | `Slot(n)` (`SlotNumber`, from 1), `Ssa(i)` (`SSAValue`, from 1), `Global(module, name)` (`GlobalRef`), `Literal(value)`. |
| `Target`, `Rhs` | An assignment's left side (a slot or a global) and its value (a call's, or an operand's). |
| `Stmt` | `Call` (callee first), `Atom` (an operand read into SSA, as `%5 = x`), `Assign`, `Goto`, `GotoIfNot`, `Ret`, `Unreachable` (a `ReturnNode` with no value), `Newvar`, `Isdefined`. |
| `CodeInfo` | `code`, `slotnames` (arguments first) and `nargs`. |
| `well_formed(ci)` | Equal to `specs.well_formed`: the arguments among the slots; at least one statement; every slot in range; every jump to a statement; every `SSAValue` of an earlier statement that has a value (a call, an atom or `isdefined`); every call with a callee; and the last statement a terminator (`goto`, `return` or `unreachable`), so control can't run off the end. |

**Not yet** (#333's checklist): dominance of each SSA use by its definition, which SPEC.md will
claim; and a printer in `CodeInfo`'s style. `method`, `EnterNode` and `new` come with M6, M7 and
M10.

## How it is checked

- **Proofs:** every function is proved equal to its spec. The checker's loop and the SSA bound
  past the code's end are proved in `proofs/Checks.antt`, the rest by the tactic. Four planted bugs
  were refused: an SSA use of its own statement, a `goto` counted as having a value, a jump to
  statement 0, and the terminator read from the first statement.
- **Tests:** `src/tests.rt` (`bazel test //crates/ir:ir_test`) checks lowered code that is
  accepted, a branch and a loop among it, and ten ways to be out of range.
- **Not checked:** against Julia. The lowering difftest (#335) will be the first to compare shapes.

## Pitfalls

None recorded yet.
