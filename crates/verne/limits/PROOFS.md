# limits: proof ledger

What `limits` claims, and how each claim stands (#369; the format is `tools/typescript/src/proof_ledger.ts`'s).

| Id | Claim | Status | Rests on |
|---|---|---|---|
| `limits.cli` | the `verne` binary's profile fits its stack (its calls' frames, at `CALL_FRAME_BYTES` each, take at most `stack_bytes`) and no layer bounds below the one before it (`parse_depth ≤ type_depth`) | proved: `cli` | |
| `limits.difftest` | the drivers' profile does too | proved: `difftest` | |
| `limits.testing` | the test runners' profile does too | proved: `testing` | |
| `limits.runtime-cli` | the binary's runtime profile (#1688, `runtime::cli`) holds `cli()`'s bounds unchanged, the recursion, tail calls off (RFC 13), and effects performed as told | proved: `cli` | `limits.cli` |
| `limits.runtime-difftest` | the drivers' runtime profile holds `difftest()`'s bounds, the recursion, tail calls off, effects kept | proved: `difftest` | `limits.difftest` |
| `limits.runtime-testing` | the test runners' runtime profile holds `testing()`'s bounds, the recursion, tail calls off, effects kept | proved: `testing` | `limits.testing` |
| `limits.reference` | ADR 0008's reference profile pins the values that must match Julia 1.14.0-rc1: tail calls off, the drivers' bounds, effects kept | proved: `reference` | `limits.difftest` |
| `limits.marks` | every function ends and never panics | proved: `marks` | |
