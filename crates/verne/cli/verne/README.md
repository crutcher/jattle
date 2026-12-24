# verne: run a Julia file

`verne FILE` runs a Julia file of M4's subset (#291): `Int64`, `Bool` and `nothing`, the builtins,
globals, comparison chains, `&&` and `||`, blocks, `print` and `println`. It prints what the program
prints, as `julia FILE` does, using [`cli`](..)'s `interpret`.

## Running it

```sh
bazel build //crates/verne/cli/verne:verne
printf 'x = 6\ny = 7\nprintln(x * y, x < y <= 8)\n' > /tmp/a.jl
bazel-bin/crates/verne/cli/verne/verne /tmp/a.jl
# 42true
```

- **Input:** the path of a Julia source file, the one argument.
- **Output:** on standard output, what the program prints. When it stops at an exception, a syntax
  error or a lowering error, then on standard error Julia's first line, `ERROR: LoadError: ` and
  `cli::report`'s text, such as `BoundsError: attempt to access Tuple{Int64} at index [2]`,
  `ParseError:`, or `not supported by verne yet` for what verne doesn't have yet. Then a line
  `in expression starting at FILE:LINE`. A lowering error's text is Julia's for its kind (#418). At a syntax
  error, the statements before it run first, as in Julia.
- **Exit code:** 0 when the program finishes; 1 on an exception, a syntax or lowering error, a file
  too large, a failed read or write, or no file named (`ERROR: usage: verne FILE`).
  Julia exits 1 on an error too.

## How it is checked

- **Tests** (`src/main.rt`, #1189): `home_tags` gives no tags for a path under a directory that doesn't
  exist, whatever `HOME` is. The test is unconfined, as the host is, so it returns its verdict.
- **Proved never to panic,** and memory safe: every function is `#[never_panics]`, and the build
  checks them.
- **What it does is `cli::session`'s** (#313): a pseudo-main with no IO, proved to give every effect
  of a run (the bytes for stdout and stderr, then the exit status) from the arguments and the file
  read. `main` only reads the arguments, the working directory, and the file
  `cli::session::wanted_file` names (by its absolute path, as Julia opens it, #487), and which of
  that path's prefixes is `HOME` (`home_tags`, for the `~` form), and performs
  the effects in order, each as soon as `cli::session::step` gives it: a program's output appears while it
  runs (#921), a few milliseconds after it is made at most. That `main` does so is by reading it and by `tools/python/binary_check.py`, which runs
  this binary on the conformance programs byte for byte; it isn't a proof, since `main` is
  `#[unconfined]` (`std::fs::read` is, and Rattle has no confined stderr yet, #556).
- **The native stack:** the interpreter recurses along a node's arguments, and a file's top level is
  one node, so `main` runs the session on a thread with a 1 GiB stack (`thread::join_with_stack`),
  reserved, not used until needed (#310). 2,000,000 statements run (in 31 s, with 2 GiB of memory);
  presubmit runs 300,000. The stack is outside every theorem (SPEC.md).
- **Tested:** by the conformance programs (#292), against `julia`'s output and exit code.
