# jattle: run a Julia file

`jattle FILE` runs a Julia file of M4's subset (#291): `Int64`, `Bool` and `nothing`, the builtins,
globals, comparison chains, `&&` and `||`, blocks, `print` and `println`. It prints what the program
prints, as `julia FILE` does, using [`cli`](..)'s `interpret`.

## Running it

```sh
bazel build //crates/cli/jattle:jattle
printf 'x = 6\ny = 7\nprintln(x * y, x < y <= 8)\n' > /tmp/a.jl
bazel-bin/crates/cli/jattle/jattle /tmp/a.jl
# 42true
```

- **Input:** the path of a Julia source file, the one argument.
- **Output:** on standard output, what the program prints. When it ends in an exception, then on standard error a line, as Julia's
  `ERROR: ` and the exception: `DivideError: integer division error`, `MethodError`,
  `UndefVarError`, `TypeError: ...`, `StackOverflowError`, or `not supported by jattle yet` for
  what M4 doesn't have (strings, other functions). At a syntax error, the statements before it
  run first, as in Julia.
- **Exit code:** 0 when the program finishes; 1 on an exception, a syntax error (`ERROR: syntax
  error`), a file too large, a failed read or write, or no file named (`ERROR: usage: jattle FILE`).
  Julia exits 1 on an error too.

## How it is checked

- **Proved never to panic,** and memory safe: every function is `#[never_panics]`, and the build
  checks them. What it writes to standard output is `interpret`'s output, which is proved to be
  `run`'s; that this file writes those bytes and no others is by reading its 80 lines, not yet a
  proof: `main` is `#[unconfined]`, because `std::fs::read` is. #313 tracks the proof of its
  writes.
- **The native stack:** the interpreter recurses along a node's arguments, and a file's top level is
  one node, so `main` runs `interpret` on a thread with a 1 GiB stack (`thread::join_with_stack`),
  reserved, not used until needed (#310). 2,000,000 statements run (in 31 s, with 2 GiB of memory);
  presubmit runs 300,000. The stack is outside every theorem (SPEC.md).
- **Tested:** by the conformance programs (#292), against `julia`'s output and exit code.
