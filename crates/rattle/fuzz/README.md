# fuzz: check's properties, run for as long as they are given

`fuzz` runs [`check`](../check) properties until a budget of time or cases is spent, where a test runs a few
hundred cases. A fuzz binary names its properties with `fuzz_targets!`, and each is a target of its
own. [`nat_fuzz`](../../math/nat/fuzz) is the first: the laws of `Nat`.

**Use it when** a property already holds in `bazel test`, and is worth minutes or hours more: rare
carries, long inputs, combinations that a few hundred cases don't reach.

**Not for** the check that runs on every change: that is `check` in a `rattle_test`, with a fixed seed.
Nor for comparing with a reference implementation, which is a differential test.

## A fuzz binary

The properties are public unit structs in a library, so that a test and a fuzz binary share them:

```rust
use fuzz::fuzz_targets;
use laws::{AddsBack, Distributes};

#[never_panics]
#[unconfined]
fn main() -> u8 {
    fuzz_targets!(AddsBack, Distributes)
}
```

```
bazel build //crates/math/nat/fuzz:nat_fuzz
bazel-bin/crates/math/nat/fuzz/nat_fuzz AddsBack --seconds 60 --seed 7
```

| Argument | What it does |
|---|---|
| `TARGET...` | The properties to run, by their structs' names. With none, every one, in turn. |
| `--seconds N`, `--cases N` | Each target's budget: it stops at whichever comes first. With neither, 10 seconds. |
| `--seed N` | Where the cases are drawn from, 1 if it isn't given. |
| `--list` | Names the targets, and runs none. |

It reports to standard error. The exit status is 0 if every target held, 1 if one failed, and 2 if the
command line is wrong.

## Modules

| Module | What it holds |
|---|---|
| the crate root | `fuzz_targets!`, a binary's whole `main`. |
| `options` | The command line: `parse`, `Options`, and `Budget`, whose `is_spent` is proved to be `specs.spent`. |
| `session` | One target's run, with no I/O: `next` gives a case, `run` runs it, and what to do about it comes back as `Effect`s. |
| `host` | The I/O: it reads the arguments and the clock, and performs the effects. |

## Semantics

- **A run is a `check` run, only longer.** Case K of seed S is `check`'s case K of seed S, so a test
  with that seed and more than K cases draws it too.
- **A failure ends its target,** since a longer run would mostly find the same bug again. The other
  targets still run.
- **The budget is checked between cases.** Every case ends, since a property is total, but a long one isn't
  cut short.

## How it is checked

- **Proofs:** nothing in it panics, and it is total but for the host. That includes running a case, since
  `check`'s properties are total. The build proves that `options` and `session` do no I/O, and that
  `Budget::is_spent` says exactly when a budget is spent. That a session stops then is tested, not proved.
- **By inspection:** `host`, which reads the arguments and the clock, runs the session's loop, and performs
  its effects ([ADR 0002, case 0004](../../../adr/0002-prove-to-a-proxy-at-the-boundary/0004-fuzz-binary.md)).
- **Tests:** `crates/rattle/fuzz/tests`, in a package of its own because it uses `expect`: sessions run
  against a host in memory.

## Pitfalls

- **What the proofs leave can still end the whole run:** a stack overflow, or no memory. (A property can't
  panic, since `check` is `#![never_panics]`.) The fuzzer can't catch one, shrink it, or go on.
- **`bazel run` changes the working directory.** Build the binary, and run it from `bazel-bin`.
