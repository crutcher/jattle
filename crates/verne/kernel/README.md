# kernel: Julia's `Base` on a machine of our own

A research crate of RFC 02, unproved. It runs a Julia program with nothing of Julia beside it: Julia's own parser, lowerer and `Base` are data in an *image*, a file that rc1 wrote once, and the kernel steps through their lowered code. Values, memory, types, method choice, primitives and the C functions are its own.

**Use it when** you want to know what rc1 prints, or whether an idea about the definition of Julia survives real code.

**Not for** anything that rests on a proof: there is none here. It answers as rc1 does, or stops and says why (status 70); where it was wrong before, and what is still borrowed, is in [the log](../../../docs/frontier/rfc02/kernel/LOG.md) and [the ledger](../../../docs/frontier/rfc02/kernel/LEDGER.md).

## See it

Builds the kernel and the image, runs programs on both sides, and compares; under a minute the first time.

```bash
crates/verne/kernel/see.sh JULIA [FILE.jl]...
```

## Run a program

`JULIA` is Julia 1.14.0-rc1.

```bash
bazel build //crates/verne/kernel:kernel_unproved
```

```bash
crates/verne/kernel/export/export.sh JULIA /tmp/base.img
```

```bash
bazel-bin/crates/verne/kernel/kernel_unproved /tmp/base.img run FILE.jl
```

`export.sh JULIA OUT Test Random` puts packages into the image. After `FILE.jl`: `--stats` (steps and time), `--profile` (steps by method), `--trace` (each exception, with its frames), `--limit STEPS`.

For a quick loop without Bazel: `build.sh crates/verne/kernel/src OUT -O3`, a few seconds.

## Tests

| What | How |
|---|---|
| The 204 conformance programs against rc1 | `check.py KERNEL IMAGE JULIA --native FOLDER tests/conformance/run tests/conformance/unsupported` |
| Every primitive against rc1's compiled code and its C functions | `tests/intrinsics/run.sh SEED SCALE compiled` (or `c`) |
| Base's elementary functions, bit for bit | `tests/math/sweep.sh KERNEL IMAGE JULIA OUT COUNT` |
| The examples in Base's documentation, a thousand programs | `tests/docs/docs.py KERNEL IMAGE JULIA OUT` |
| How often programs ask for an object's number or its address ([asks.md](../../../docs/frontier/rfc02/kernel/asks.md)) | `asks.py FOLDER` after `check.py` or `docs.py` with `--asks FOLDER`; `asks.py --check KERNEL IMAGE` for the counters |
| Single questions that were once wrong | run a file of `tests/programs` on both |
| Julia's own test files, a statement at a time | `tests/suite/suite.py KERNEL IMAGE JULIA FOLDER FILE...` |

## Limits

One machine (Linux, x86-64), one Julia (rc1, compared at `-O1`), nothing is ever freed, and no program from outside is safe to run: a wild address stops the kernel only if it leaves its memory.
