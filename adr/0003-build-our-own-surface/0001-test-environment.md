# 0003/0001: A test environment stronger than `#[test]`

- **Status:** Landed (#965, #966, #969, #978). It first planned a `test_env!` macro; a macro can't put a
  contract on the functions it writes (#942), so the surface is a runner.
- **Limit:** a Rattle test is `#[test] #[partial] fn NAME() always io { ⊤ }` with `assert!`: it may run
  forever, do any I/O and panic, so the proofs cover what a test calls but not the test.
- **Surface:** `testkit`'s runner. `Env::check` runs a body `(&mut Log, &mut Rng) -> Result<(), Failure>`:
  total, never panics, no I/O, so the body can't print, and in a `#![never_panics]` crate can't panic.
  Its checks go into a pure `Log`; an `Err` ends it. `Log::finish` is the one host
  ([0002/0002](../0002-prove-to-a-proxy-at-the-boundary/0002-test-host.md)). `expect`'s checks are named
  for their environment, and `prove_that!` is proved at build ([0005](../0005-test-environments/README.md)).
- **Over:** Rattle's `#[test]`, `testkit`'s `Recorder` and `Rng`, `expect`'s matchers.
