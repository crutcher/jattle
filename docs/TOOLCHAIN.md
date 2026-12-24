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

## One cache for all your checkouts

Bazel keeps what it built and proved for each checkout apart, so a new clone or worktree proves
everything again. A shared disk cache avoids that. Put this in your `~/.bazelrc`:

```
build --disk_cache=~/.cache/bazel-disk
build --guard_against_concurrent_changes=full
build --experimental_disk_cache_gc_max_size=80G
build --experimental_disk_cache_gc_idle_delay=1m
```

With it, a build of `//crates/verne/cli/verne:verne` in a second checkout of the same commit took 11
seconds instead of about ten minutes, with 159 of 164 actions from the cache (on 16 vCPUs, while
other work ran). After a change, Bazel still proves whatever depends on it.

- `--guard_against_concurrent_changes=full` keeps a result out of the cache if one of its sources
  changed while it was being made. By default Bazel looks only at this repository's sources, and not
  at the Rattle checkout beside it.
- Bazel trims the cache to the size given, oldest entries first, once one of its servers has been idle
  for the delay. A `bazel shutdown` right after each build leaves no time for that. One commit of
  Verne takes about 10 GB.
- The cache is trusted: an entry stands for a proof that isn't run again. Share it between your own
  checkouts, not with people whose builds you wouldn't trust. `--disk_cache=`, with no path, builds
  without it.
- Each checkout still has an output base of several GB. Run `bazel clean --expunge` in a worktree
  before you remove it.
- This is in `~/.bazelrc` and not in this repository's `.bazelrc`, since where to keep the cache, and
  how much of it, is for each machine.

## Commands

```sh
bazel build //...                          # build and prove everything
bazel run //crates/verne/lexer:lexer.dev        # recheck only what changed, without a verdict
bazel test //...                           # unit and conformance tests
tools/shell/presubmit.sh                         # everything above, before a pull request is pushed or merged
```
