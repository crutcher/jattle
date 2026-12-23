# verne

Julia in [Rattle](https://github.com/anthropics/rattle): a new implementation of the core of the
[Julia](https://julialang.org) language, written in Rattle and verified as it is built.

## Project overview

*Last updated 2026-12-23 00:01 UTC. This section is refreshed at most every 8 hours.*

### What Verne is

Verne implements the core of Julia, following Julia 1.14 exactly, in Rattle. Rattle is a language
like Rust whose functions carry contracts, and its compiler proves them. So each part of Verne
comes with a written specification, and the build fails unless the code is proved to meet it.
The aim is a Julia whose behavior is pinned down in writing and checked, piece by piece, against
Julia itself.

### How a program runs

`verne FILE.jl` takes a source file through the same stages Julia does:

1. **Lexing and parsing** (`crates/lexer`, `crates/syntax`): source to a syntax tree, shaped like
   the one Julia's own parser (JuliaSyntax) builds.
2. **The AST** (`crates/ast`): the tree as Julia's `Expr`.
3. **Lowering** (`crates/lower`): each statement to Julia's lowered form, a flat list of simple
   steps.
4. **Running** (`crates/eval`): the lowered code is interpreted, with Julia's types
   (`crates/types`), its method tables and multiple dispatch (`crates/dispatch`), and its
   builtins.

Supporting libraries do exact arithmetic (`nat`, `bigint`, `bigfloat`) and testing (`check`,
`expect`). [docs/LIBRARIES.md](docs/LIBRARIES.md) lists them all.

### How it's checked

- **Proofs:** every function in the main crates is proved equal to its specification when it is
  built.
- **Conformance programs:** 77 Julia programs whose output and error messages must match Julia's
  byte for byte. The parser is checked against Julia's trees for 320 source files. The few
  remaining differences are listed, each with its reason.
- **Differential testing:** for each of ten parts, thousands of generated cases run through Verne
  and through Julia, and must agree.

### What runs today

Integers, floats and booleans with their arithmetic and comparisons; tuples and ranges;
variables with Julia's scope rules; `if`, `while` and `for`; functions with typed parameters,
default arguments and multiple dispatch, including `Union{…}`, `Tuple{…}` and `Type{T}` in
signatures. Errors print as Julia prints them, down to a `MethodError`'s list of the closest
candidates. For example, this program prints the same under Verne as under Julia:

```julia
function collatz(n)
    steps = 0
    while n != 1
        n = n % 2 == 0 ? n ÷ 2 : 3n + 1
        steps += 1
    end
    steps
end

area(r::Float64) = 3.14159 * r * r
area(w::Int, h::Int = w) = w * h

println(collatz(27))   # 111
println(area(2.0))     # 12.56636
println(area(3))       # 9
println(area(3, 4))    # 12
```

**Not yet:** strings, arrays, `struct`s, exceptions (`try`/`catch`), keyword arguments in
definitions, `Vararg` parameters, closures and modules. A program that uses them stops with "not
supported by verne yet", by design, rather than guessing at an answer.

### What's next

In order:
1. `Vararg` parameters;
2. `struct`, `abstract type`, and `typeof`, `isa` and `<:` in programs;
3. strings;
4. then `try`/`catch`, with exceptions as values.

The test tooling is moving its program generators onto syntax trees, from string building.

| Milestone | State |
|---|---|
| Lexer, parser, test matchers | done |
| Expressions; lowering and control flow | nearly done |
| Types; functions and multiple dispatch | in progress |
| Heap and arrays; parametric types; exceptions and text; modules; metaprogramming | ahead |

The plan lives in [GitHub issues](https://github.com/crutcher/verne/issues) and
[milestones](https://github.com/crutcher/verne/milestones).

### Where to start reading

- [docs/SPEC.md](docs/SPEC.md): the design and the claims Verne makes.
- [docs/design/](docs/design): one note per subsystem (types, dispatch, numbers, testing, the
  program generators).
- Each crate's README says what it offers and how it is tested.
- To build Verne you need the Rattle compiler, built from source:
  [docs/TOOLCHAIN.md](docs/TOOLCHAIN.md). Then `bazel build //crates/cli/verne` builds the
  binary, `bazel-bin/crates/cli/verne/verne FILE.jl` runs a program, and
  `tools/shell/presubmit.sh` runs every check.
- To work on it: [AGENTS.md](AGENTS.md) and [docs/PITFALLS.md](docs/PITFALLS.md).
