# Toolchain

Jattle is built by the Rattle compiler, which has no binary release and has to be bootstrapped from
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
`../rattle/rattle/build/rattle`.

## Pointing Jattle at it

`MODULE.bazel` expects the checkout beside this one, at `../rattle`. For a checkout elsewhere, such
as from a git worktree, put the path in `user.bazelrc`, which git ignores:

```
common --override_module=rattle=/absolute/path/to/rattle/rattle
```

## Commands

```sh
bazel build //...                          # build and prove everything
bazel run //crates/syntax:syntax.dev       # recheck only what changed, without a verdict
bazel test //...                           # unit and conformance tests
```
