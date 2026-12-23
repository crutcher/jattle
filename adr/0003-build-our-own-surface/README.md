# 0003: Where Rattle's surface is thin, build our own clean library over its machinery

- **Status:** Accepted, 2026-12-23
- **Decided by:** the maintainer
- **Builds on:** [0002](../0002-prove-to-a-proxy-at-the-boundary/README.md)

## Context

[ADR 0002](../0002-prove-to-a-proxy-at-the-boundary/README.md) puts a proved proxy at each boundary with
the outside world. Some limits are not at that boundary but in what Rattle exports: its `#[test]` gives a
test no stronger environment than "may run forever, do any I/O, and panic" (`#[partial]`,
`always io { ⊤ }`, `assert!`); its lemma libraries leave gaps (#136); its std leaves out what verne needs
(#556). Working around such a gap at every call site repeats the workaround and hides the missing
surface.

## Decision

Where Rattle's exported surface limits us, Verne **rebuilds a clean library as its own surface**: an API
designed for what Verne needs, which **reuses Rattle's machinery internally** and fills out what Rattle
leaves thin. Verne's code programs and proves against that library, not against Rattle's bare surface.

- **The library is ours to shape:** its names, its contracts and its laws state what Verne relies on,
  and follow [ADR 0002](../0002-prove-to-a-proxy-at-the-boundary/README.md) where it meets the outside
  world (a proved core, one thin host).
- **It reuses, it doesn't fork:** it calls Rattle's machinery (its types, its std, its tactics) inside.
  Nothing here edits or copies Rattle; gaps only Rattle can close are filed upstream.
- **It is a foundation library,** held to that standard: layered docs, laws tested, misuse and
  unfindability treated as defects.

## Consequences

- **One place to change** when Rattle grows or changes the surface beneath.
- **Stronger environments than Rattle's,** where a macro or a wrapper can impose them (a test body that is
  total, panic-free and free of I/O), with Rattle's prover checking the stronger rules.
- **Precedents:** `crates/rattle/facts` (lemma and FP libraries over AnTT's and Rattle's), `testkit`,
  `expect` and `check` (a testing surface over Rattle's test runtime), `show` (formatting).

## Cases

| Case | Surface | Over | Status |
|---|---|---|---|
| [0001](0001-test-environment.md) | A test environment: a test body total, panic-free and free of I/O, its checks as data; one host per runner | Rattle's `#[test]`, `testkit`'s `Recorder` | Planned |
