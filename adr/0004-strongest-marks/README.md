# 0004: Our own code carries the strongest marks it can prove

- **Status:** Accepted, 2026-12-23
- **Decided by:** the maintainer
- **Builds on:** [0002](../0002-prove-to-a-proxy-at-the-boundary/README.md), [0003](../0003-build-our-own-surface/README.md)

## Context

Rattle's marks state what code can't do: `#![total]` (every function ends), `#![never_panics]` (none
panics), `limited_to no_effects` (none does anything outside its result). Before this decision every
library was `#![total]`, none was `#![never_panics]` although the spec asked that Julia-handling code
never panic, and no function was limited to no effects. The rule was stated three ways (SPEC's rules,
AGENTS.md, CRATES.md). Such marks make code safe to call from a strong environment, such as a test
body that can't panic, and they are what lets a compiler be more aggressive: a total, panic-free,
effect-free call can be dropped, shared, reordered or run in parallel.

## Decision

Verne's own implementations carry the strongest marks that prove, on the code itself, not only in a
wrapper around it.

- **Every library root is `#![total]` and `#![never_panics]`.** A function opts out only with a reason
  it states: `#[partial]` because it prints (through `show::report`, whose `std::io::write` is
  partial) or is a test; `panics_only_if { ⊤ }` because it is `expect`'s `assert_that_panics!` or a
  test not yet on the runner ([0005](../0005-test-environments/README.md)).
- **`limited_to no_effects`** is added bottom-up, function by function, callees first, until Rattle
  has a crate-level form (#960).
- **Fewer `requires`:** a precondition the type or the structure can carry instead (as `check`'s
  `Pick`, non-empty by construction) is preferred, and a closure is taken as `Unconditional` where it
  can be.
- **The marks are worth having for future compilers,** whatever today's toolchain does with them.
- **Local restructuring is in scope** where it lets AnTT or Rattle prove a tighter property, provided
  it doesn't explode performance.

## Consequences

- `tools/typescript/src/crate_docs.ts` checks both root marks on every library; a library that lacks one yet
  is listed in its `PENDING_MARKS`, with the issue that adds it.
- The recurring tightening review ([docs/META_CYCLE.md](../../docs/META_CYCLE.md)) drives the work
  bottom-up, and records a marks survey per crate.
- SPEC's rule "code that handles Julia input never panics" is enforced by the mark, not by review.
- Tracking: #950.
