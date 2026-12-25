# prove: proof ledger

What `prove` claims, and how each claim stands (#369; the format is `tools/typescript/src/proof_ledger.ts`'s).

| Id | Claim | Status | Rests on |
|---|---|---|---|
| `prove.ok` | `prove_ok` gives the value of an `Ok` or a `Some`, and a call whose value may be absent is refused at build | proved: `ProveOk::prove_ok` | |
| `prove.err` | `prove_err` gives the error of an `Err`, and a call whose value may be `Ok` is refused at build | proved: `ProveErr::prove_err` | |
| `prove.marks` | every function ends and never panics, but those that state an exemption with its reason (`#[partial]` for a printer or a test, `panics_only_if` for an abort by design); a caller's proof uses both | proved: `marks` | |
