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
| `cli()`, `difftest()`, `testing()` | The profiles. Each proves `fits` (its parser's levels and its calls' frames fit its stack together: `parse_depth · PARSE_LEVEL_BYTES + call_depth · CALL_FRAME_BYTES ≤ stack_bytes`) and `layered` (no layer bounds below the one before it: `parse_depth ≤ type_depth`, so what parses also lowers) |
| `CALL_FRAME_BYTES`, `PARSE_LEVEL_BYTES` | The stack a waiting call takes, at most, 4 KB (measured at about 2.3 KB), and a level of the parser's recursion, 512 bytes (measured at 230) (#1254) |
| (values) | `cli` covers Julia 1.14.0-rc1's working range on its 1 GiB stack (#1254): 400,000 parser levels (about 14,800 levels of nesting, where Julia's parser overflows near 9,675 on 8 MiB) and 200,000 calls (Julia runs past 150,000). Its fuel is 2^62 steps a statement, which no run spends (RFC 02, #921): a program that never ends runs until it is stopped, as in Julia, and `verne` writes what it does as it runs (with `--machine`, before each next move; with the recursion, at each top-level statement's end). A deep recursion now meets `call_depth` (`StackOverflowError`) where it used to run out of fuel near 100,000 calls. `difftest` and `testing` keep 2,000 and 100,000: their programs run on 1 GiB stacks too, and don't nest deeper. |

The values started as the constants they gathered; #1254 set `cli`'s to cover Julia 1.14.0-rc1's working
range on its target.

## How it is checked

- **Proofs:** the crate is `#![total]` and `#![never_panics]`, and limited to `no_more` (`specs/Allows.antt`);
  each profile's `fits` and `layered` are proved in its contract.
- **Tests** (`src/tests.rt`): each profile's values, and the fit as numbers.

## Pitfalls

None recorded yet.
