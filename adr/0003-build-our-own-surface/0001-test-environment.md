# 0003/0001: A test environment stronger than `#[test]`

- **Limit:** a Rattle test is `#[test] #[partial] fn NAME() always io { ⊤ }` with `assert!`: it may run
  forever, do any I/O and panic, so the proofs cover what a test calls but not the test (129 such tests).
- **Surface:** a macro (`test_env!`) that writes each test as two functions. The **body** is `#[total]`,
  may not panic, and has no `always io` clause, so Rattle proves it terminates and touches nothing
  outside; its checks append failures to a pure `Log` (`expect!` in place of `assert!`). The **host**, the
  same text for every test, is `#[test] fn NAME() -> u8 always io { ⊤ }`: it makes the log, calls the
  body, prints the failures and gives the status ([ADR 0002](../0002-prove-to-a-proxy-at-the-boundary/README.md)'s one thin host).
- **Over:** Rattle's `#[test]` and `macro_rules!`, `testkit`'s `Recorder` (whose printing moves to the
  host), `expect`'s matchers.
- **Then:** a test may state `ensures passes { log.new.failures ≡ [] }`; where the tactic proves it, the
  test holds for every build, not only when run. Seeds, fixtures and files come in as the body's arguments,
  so a WASM or in-process runner is another host for the same bodies.
- **Status:** planned. First a spike: can a `macro_rules!` expansion carry a function's contract and
  `#[test]`? Then the pure `Log`, `test_env!`, and the tests' migration crate by crate.
