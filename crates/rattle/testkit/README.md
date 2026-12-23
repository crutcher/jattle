# testkit: what the testing libraries share

`testkit` is the bottom of the testing stack: a `Recorder` of a test's failures, and `Rng`, a seeded
generator of random numbers. It re-exports `Text` and `report` from [`show`](../show), so tests keep
writing `testkit::Text`. [`check`](../check) and [`expect`](../expect) are built on it.

**Use it when** a test records failures and returns its exit status (`Recorder`), or needs
reproducible random numbers outside `check`'s choice stream (`Rng`).

**Not for** generating test values: `check`'s generators draw from a stream that shrinks, and `Rng`'s
numbers don't. Nor for checking values: `expect`'s matchers say what was expected and found.

## The surface

| Item | What it does |
|---|---|
| `Recorder::new()` | A recorder with no failures. |
| `Recorder::fail(&mut self, message)` | Prints `message` to standard error, and counts a failure. `#[partial]`, since it prints. |
| `Recorder::failures(&self)` | How many failures it has recorded. |
| `Recorder::finish(self) -> u8` | The test's exit status: 0 if nothing failed, 1 if something did. |
| `Rng::new(seed)`, `next()` | splitmix64: the same seed gives the same numbers. |
| `Rng::below(n)` | A number from 0 to `n - 1` (0 if `n` is 0), nearly uniform. |
| `Text`, `report` | From `show`: a message built in pieces, and writing bytes to standard error. |

## Semantics

- **A `Recorder` is linear.** It has no `Drop`, so a test must `finish` it, and can't record a
  failure and forget to fail. To read the count and still finish, call `failures()` first.
- **Everything is total** except `Recorder::fail`, which prints.

## How it is checked

- **Proofs:** totality, and `below`'s bound.
- **Tests:** `crates/rattle/testkit/tests`, in a package of its own because it uses `expect`, which is built
  on `testkit`: `Rng` is reproducible and in range, and an empty recorder finishes with 0.

## Pitfalls

- **Dropping a `Recorder` is a build error** ("a value that can't be dropped is lost here"): `finish`
  it, on every path.
