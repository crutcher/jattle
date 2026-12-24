# base_testing: matchers on base's values

`base`'s testing subcrate ([docs/CRATES.md](../../../../docs/CRATES.md#a-testing-subcrate)): matchers on an
`Outcome`, for `base`'s tests and for every crate whose tests check what Verne's evaluator gives
(#977). Each works with every check form of [`expect`](../../../rattle/expect), `prove_that!` included.

**Use it when** a test checks that evaluation threw an exception of a kind, or one that matches, or
returned a value that matches, by the outcome itself rather than its printed text.

**Users:** none yet, ahead of demand (#1120). `eval`'s and `lower`'s tests compare whole exceptions,
messages included (`Run::threw(Exception::ErrorException(b"…"))`), which is stronger than a kind, so
they keep `eq`. A test that can't know the message, as a property over generated programs, is the
first user.

**Not for** the printed form of an error, which is what Julia's error text tests compare: that is
`Show` and the `eq` of bytes.

## What it offers

```rust
verify_that_pure!(outcome, throws(ExceptionKind::DivideError))?;
expect_that_pure!(log, outcome, returns(eq(Value::Int(3))));
prove_that!(outcome, thrown(anything()));
```

| Matcher | Matches an `Outcome` that |
|---|---|
| `throws(kind)` | threw an exception of that `ExceptionKind` (`Exception::kind`, `base`'s Julia type of an exception) |
| `throws_that(m)` | threw an exception whose kind `m` matches |
| `thrown(m)` | threw an exception that `m` matches |
| `returns(m)` | returned a value that `m` matches |

Each has a spec in `specs/Lib.antt` (`throws_is`, `thrown_is`, `returns_is`), so a proof sees through it.

## How it is checked

- **Proofs:** the crate is `#![total]` and `#![never_panics]`; each matcher's `matches` is its spec, and
  `throws(kind)` states the matcher it builds.
- **Tests:** a `prove_that!` of each matcher on concrete outcomes is proved at build; on the runner, each
  matcher passes on the outcome it names and fails on the others.
- **Plants refused:** `prove_that!` of a `DivideError` outcome against `throws(ExceptionKind::TypeError)`.

## Pitfalls

- **Import `base`'s values from `base::values`:** `Exception`, `ExceptionKind`, `Outcome`, `Value`.
