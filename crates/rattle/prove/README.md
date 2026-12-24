# prove: unwrapping that the caller proves

`prove_ok` and `prove_err`: a safe unwrap whose precondition is a `requires`, so the build makes every
call site show which variant it has, in any environment. Rattle's `expect` gives the same only in a
`#![never_panics]` context, where its panic is a goal; in a context that may panic, it panics.
`unwrap_unchecked` has the `requires`, but is `unsafe`. Part of our own surface over Rattle's
(ADR 0003).

**Use it when** code knows, and can show, that a `Result` is `Ok` (or `Err`) or an `Option` is `Some`:
after a check, from a contract, or on a value the prover can evaluate.

**Not for** a value that may really be the other variant: handle it (`match`, `unwrap_or`), or return
the error.

**Users:** none yet, ahead of demand (#1120). The first are `Result`s whose `Ok` a contract can state.
`types_testing`'s `put` and `tup` return `Err` only for a store past `u32`'s range, so a contract
saying so would let tests `prove_ok()` them in place of `?`.

## What it offers

```rust
use prove::{ProveErr, ProveOk};

if first.is_some() {
    let x = *first.prove_ok();      // the branch is the proof
}
let e = parse(b"").prove_err();    // a contract that says the empty input fails
```

| Item | On | Takes | Gives |
|---|---|---|---|
| `ProveOk::prove_ok(self)` | `Result<T, E>` | `requires`: it isn't `Err` | `T`; `ensures self ≡ Ok result` |
| `ProveOk::prove_ok(self)` | `Option<T>` | `requires`: it isn't `None` | `T`; `ensures self ≡ Some result` |
| `ProveErr::prove_err(self)` | `Result<T, E>` | `requires`: it isn't `Ok` | `E`; `ensures self ≡ Err result` |

Each can't panic: its other arm is `unreachable!()`, which the `requires` makes unreachable, so the crate
is `#![never_panics]`.

## How it is checked

- **Proofs:** each impl's `ensures`, and that its `unreachable!()` arm is never reached.
- **Tests:** each call's value is proved where it's written (`prove!`), including from a branch.
- **Plants refused:** `prove_ok` on an `Err`; `prove_ok` on any slice's `first()`, with no check before
  it; an impl whose other arm isn't excluded.

## Pitfalls

- **Import the trait:** `use prove::ProveOk;`, or the method isn't found.
- **A value the prover can evaluate needs no check:** `vec![1, 2, 3].first().prove_ok()` is proved as it
  stands.
