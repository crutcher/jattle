# limits: Verne's own resource limits, one record set per target

Verne is total, so wherever Julia nests or recurses until its native stack runs out, or loops without
end, Verne needs a bound. `Limits` holds every such bound (RFC 12, #1248): the parser's depth, a type's
nesting, the call depth, a run's fuel, and the stack the host gives the program. A profile gives their
values for one target: `cli()` for the `verne` binary, `difftest()` for the differential drivers, and
`testing()` for the test runners. Its consumers take their bounds from a profile (#1251, #1252).

`Limits` is no Julia value. No Julia binding reads or sets it; a program learns of a limit only by
reaching it, and only a host (ADR 0002) chooses the profile.

**Use it when** code needs a bound on a resource that a Julia program could exhaust: take it from the
host's profile, not a constant.

**Not for** bounds a program can never reach, which make a procedure provably total (the type decision's
fuel, `linearize`'s and printing's 2^60): those stay where they are, with a theorem that they suffice. Nor
for test generators' bounds (`MAX_LIMBS`, `TUPLE_DEPTH`).

## What it offers

| Item | What it is |
|---|---|
| `Limits` | `parse_depth` (levels of the parser's recursion, #108), `type_depth` (a type expression's nesting, #764), `call_depth` (#663), `fuel` (#664), `stack_bytes` |
| `cli()`, `difftest()`, `testing()` | The profiles. Each proves `fits` (its calls' frames fit its stack: `call_depth · CALL_FRAME_BYTES ≤ stack_bytes`) and `layered` (no layer bounds below the one before it: `parse_depth ≤ type_depth`, so what parses also lowers) |
| `CALL_FRAME_BYTES` | The stack a waiting call takes, at most: 4 KB (`eval_ir`'s frames take about 3 KB, #663) |

The values are today's constants, gathered; #1254 sets each profile's to cover Julia 1.14.0-rc1's working
range on its target.

## How it is checked

- **Proofs:** the crate is `#![total]` and `#![never_panics]`, and limited to `no_more` (`specs/Allows.antt`);
  each profile's `fits` and `layered` are proved in its contract.
- **Tests** (`src/tests.rt`): each profile's values, and the fit as numbers.

## Pitfalls

None recorded yet.
