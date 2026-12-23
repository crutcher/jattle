# Toolchain

Verne is built by the Rattle compiler, which has no binary release and has to be bootstrapped from
source. Rattle supports x86-64 Linux only.

## The pinned Rattle

| | |
|---|---|
| Repository | https://github.com/anthropics/rattle |
| Commit | `3237c1496bb7566637d2bacf51c67d8c984d4e56` |
| Bazel | 9.3.1 (through Bazelisk, from `.bazelversion`) |

Move the pin only in a pull request of its own, since a new compiler can rename goals and break
proofs.

## Building Rattle

Follow [Rattle's instructions](https://github.com/anthropics/rattle/blob/main/rattle/README.md#building-from-source).
In short:

```sh
git clone https://github.com/anthropics/rattle ../rattle
cd ../rattle && git checkout 3237c1496bb7566637d2bacf51c67d8c984d4e56
(cd antt && rustup target add x86_64-unknown-linux-musl)
(cd rattle && ./bootstrap.sh)
```

Rattle's README gives four to six hours on 12 cores, and asks for 32 GiB of memory. The result is
`../rattle/rattle/build/rattle`. On the development machine it took 2 h 8 min on 128 cores, and its
SHA-256 is `f33002fbf311d44a0c1d4df229dbcbed5bdb06e401a992fb12f615fdc35747e0`: the bootstrap is
reproducible, so a compiler built anywhere at the pin should have this hash (#6).

## Pointing Verne at it

`MODULE.bazel` expects the checkout beside this one, at `../rattle`. For a checkout elsewhere, such
as from a git worktree, put the path in `user.bazelrc`, which git ignores:

```
common --override_module=rattle=/absolute/path/to/rattle/rattle
```

If your `~/.bazelrc` uses a config that this repository doesn't define, such as
`build --config=remote`, define it in `user.bazelrc` too, for example as
`build:remote --show_timestamps`, or Bazel stops with "Config value 'remote' is not defined".

## Commands

```sh
bazel build //...                          # build and prove everything
bazel run //crates/verne/lexer:lexer.dev        # recheck only what changed, without a verdict
bazel test //...                           # unit and conformance tests
tools/shell/presubmit.sh                         # everything above, before a pull request is pushed or merged
```
