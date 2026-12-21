# run_conformance: M4's programs against Julia

Each program in [`tests/conformance/run`](../run) runs through `cli::interpret`, the core of
`jattle FILE` (#291). It must give the status and output that the reference Julia (1.14, `tools/reference_julia`) gives (#292).

## What it checks

- **Which crate:** [`cli`](../../../crates/cli), and through it the lexer, parser, `ast` and `eval`.
- **Which claims:** a program's printed output, byte for byte, and how it ends: `ok`, or the exception
  Julia names on its `ERROR:` line (`DivideError`, `MethodError`, `UndefVarError`, `TypeError`,
  `ParseError`, ...).
- **On what data:** hand-written programs over M4's subset. They cover:
  - wrapping arithmetic and its errors (`÷ 0`, typemin `÷ -1`);
  - bit operations and shifts;
  - comparisons and their chains, with Julia's evaluation order;
  - `&&` and `||`, including non-`Bool` operands;
  - globals and blocks;
  - `Bool`'s own arithmetic;
  - printing of each value;
  - Float64 literals, arithmetic with promotion, and printing.

  Each `.out` file is the status line, then what the program printed. `tests/conformance/regenerate.sh` writes it by running
  `julia FILE`, and presubmit checks that regenerating changes nothing.
- **Known differences:** [`run/known_differences.txt`](../run/known_differences.txt) lists the
  programs that must still differ; none do now. One that starts to agree fails the test until it
  leaves the list.

## Running it

```sh
bazel test //tests/conformance/run_check:run_test --test_output=errors
```

- **On success:** the log says `run: N agree, and M differ as known`.
- **On a failure:** the log names the program, then what `jattle` gives and what Julia gives.
- **To add a program:** add `run/NAME.jl` and run `tests/conformance/regenerate.sh`, with the reference
  Julia on the path.

## How it is checked

- **Tested only:** the checker is test code, and unproved. A changed expectation (`globals.out`'s
  `202` as `203`) made it fail, naming the program and both outputs.
- **The expectations:** presubmit regenerates them from the reference Julia, so they can't drift from
  Julia's.
