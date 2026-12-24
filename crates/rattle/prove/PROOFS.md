# prove: proof ledger

What `prove` claims, and how each claim stands (#369; the format is `tools/python/proof_ledger.py`'s).

| Id | Claim | Status | Rests on |
|---|---|---|---|
| `prove.ok` | `prove_ok` gives the value of an `Ok` or a `Some`, and a call whose value may be absent is refused at build | proved: `ProveOk::prove_ok` | |
| `prove.err` | `prove_err` gives the error of an `Err`, and a call whose value may be `Ok` is refused at build | proved: `ProveErr::prove_err` | |
