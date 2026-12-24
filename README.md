# verne

Julia in [Rattle](https://github.com/anthropics/rattle): a new implementation of the core of the
[Julia](https://julialang.org) language, written in Rattle and verified as it is built.

## Project overview

*Last updated 2026-12-24 05:29 UTC. This section is refreshed at most every 8 hours.*

### What Verne is

Verne implements the core of Julia, following Julia 1.14 exactly, in Rattle. Rattle is a language
like Rust whose functions carry contracts, and its compiler proves them. So each part of Verne
comes with a written specification, and the build fails unless the code is proved to meet it.
The aim is a Julia whose behavior is pinned down in writing and checked, piece by piece, against
Julia itself.

### How a program runs

`verne FILE.jl` takes a source file through the same stages Julia does:

1. **Lexing and parsing** (`crates/verne/lexer`, `crates/verne/syntax`): source to a syntax tree, shaped like
   the one Julia's own parser (JuliaSyntax) builds.
2. **The AST** (`crates/verne/ast`): the tree as Julia's `Expr`.
3. **Lowering** (`crates/verne/lower`): each statement to Julia's lowered form, a flat list of simple
   steps.
4. **Running** (`crates/verne/eval`): the lowered code is interpreted, with Julia's types
   (`crates/verne/types`), its method tables and multiple dispatch (`crates/verne/dispatch`), and its
   builtins.

Supporting libraries do exact arithmetic (`nat`, `bigint`, `bigfloat`) and testing (`check`,
`expect`). [crates/README.md](crates/README.md) lists them all, by group.

### How it's checked

- **Proofs:** every function in the main crates is proved equal to its specification when it is
  built.
- **What the code may do:** every library is proved to end and never to panic. Each also says what
  its functions may do, and the build holds them to it: nothing beyond computing (`utf8`, `facts`), or
  allocating memory and nothing else, with no IO, no system call and no thread. The few functions at
  the edge that read files or start a thread are named, each with its reason.
- **Tests:** every crate has tests of its own. Almost every test body (all but seven, which can't
  by design) is itself proved to end and never to panic, and a test moves to a proof where one can be
  made.
- **Conformance programs:** 98 Julia programs whose output and error messages must match Julia's
  byte for byte. The parser is checked against Julia's trees for 320 source files. The few
  remaining differences are listed, each with its reason.
- **Differential testing:** for each of ten parts, thousands of generated cases run through Verne
  and through Julia, and must agree.

### What runs today

Integers, floats, booleans and symbols with their arithmetic and comparisons; tuples and ranges;
variables with Julia's scope rules; `if`, `while` and `for`; functions with typed parameters,
default arguments, `Vararg` parameters (`f(xs...)`) and multiple dispatch, including `Union{…}`,
`Tuple{…}` and `Type{T}` in signatures, one inside another too. `abstract type`, `struct` and
`mutable struct`, with typed fields that `convert` what they are given, field access (`p.x`, `m.x = v`,
`m.x += 1`), and `typeof`, `isa` and `<:` on values and types. Errors print as Julia prints them, down to a `MethodError`'s list of the
closest candidates. For example, this program prints the same under Verne as under Julia:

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

mutable struct Counter
    n::Int
end
tick!(c::Counter) = (c.n = c.n + 1; c)

println(collatz(27))   # 111
println(area(2.0))     # 12.56636
println(area(3, 4))    # 12
println(tick!(Counter(2.0)))   # Counter(3): the 2.0 is converted to an Int
```

**Not yet:** strings, arrays, parametric types (`struct P{T}`), exceptions (`try`/`catch`),
keyword arguments in definitions, closures and modules. A program that uses them stops with "not
supported by verne yet", by design, rather than guessing at an answer.

### What's next

In order:
1. parametric types (`struct P{T}`), and printing an instance that holds itself;
2. strings;
3. then `try`/`catch`, with exceptions as values.

The project's Python tooling is moving to TypeScript (milestone T6), and the test tooling's program
generators onto syntax trees, from string building.

| Milestone | State |
|---|---|
| Lexer, parser, test matchers | done |
| Expressions; lowering and control flow | nearly done |
| Types; functions and multiple dispatch | in progress |
| Heap and arrays; parametric types; exceptions and text; modules; metaprogramming | ahead |

The plan lives in [GitHub issues](https://github.com/crutcher/verne/issues) and
[milestones](https://github.com/crutcher/verne/milestones).

### Potential Julia bugs

Writing a specification for each part of Julia, and comparing Verne with Julia on generated cases,
turns up places where Julia 1.14 itself looks wrong. Each one is an issue labelled
[`upstream-julia`](https://github.com/crutcher/verne/issues?q=label%3Aupstream-julia), with a small
program that shows it. Where Verne behaves differently on purpose, rather than copying the bug, a
case in [variants/](variants/README.md) says why; the same index lists the fixes in the maintainer's fork
of Julia. Open now:

- **Subtyping (`<:`):**
  - [#540](https://github.com/crutcher/verne/issues/540): unsound on tuples of unions, accepting a
    value the union misses;
  - [#579](https://github.com/crutcher/verne/issues/579): `Tuple{Vararg{Int}}` isn't split by length,
    so a true `<:` is false;
  - [#598](https://github.com/crutcher/verne/issues/598): not transitive through `Type{T}`'s kind
    over tuples.
- **Lexing and parsing:**
  - [#47](https://github.com/crutcher/verne/issues/47): a `'` after a string starts a character,
    swallowing the rest of the file;
  - [#370](https://github.com/crutcher/verne/issues/370): a `'` after a suffixed adjoint does the
    same;
  - [#537](https://github.com/crutcher/verne/issues/537): a file starting with `)` or `]` fails with
    an `AssertionError`, not a `ParseError`.
- **Parsing numbers:** [#189](https://github.com/crutcher/verne/issues/189): `parse(BigInt, …)`
  accepts a second sign and spaces that `parse(Int, …)` rejects.
- **Error messages:**
  - [#773](https://github.com/crutcher/verne/issues/773): after a struct is redefined, a
    `MethodError` lists the old type as `@world(Point, 44544:44548)`. Those are internal world-age
    numbers, which vary with the Julia build, and the hint that explains them appears only sometimes;
  - [#775](https://github.com/crutcher/verne/issues/775): calling a type that has no constructors,
    such as an abstract type, says both "no constructors have been defined" and "no method is
    defined for this combination of argument types";
  - [#776](https://github.com/crutcher/verne/issues/776): a default constructor's failed conversion
    names neither the struct nor the field, and its stack trace prints `Core.TypeEgal{Int64}` where
    Julia means `Type{Int64}`.

Reporting them upstream is [#245](https://github.com/crutcher/verne/issues/245).

### Where to start reading

- [docs/SPEC.md](docs/SPEC.md): the design and the claims Verne makes.
- [docs/design/](docs/design): one note per subsystem (types, dispatch, numbers, testing, the
  program generators).
- Each crate's README says what it offers and how it is tested.
- [variants/](variants/README.md): every place Verne deliberately fixes a Julia bug instead of copying
  it, and the fixes carried in the maintainer's fork of Julia.
- To build Verne you need the Rattle compiler, built from source:
  [docs/TOOLCHAIN.md](docs/TOOLCHAIN.md). Then `bazel build //crates/verne/cli/verne` builds the
  binary, `bazel-bin/crates/verne/cli/verne/verne FILE.jl` runs a program, and
  `tools/shell/presubmit.sh` runs every check.
- To work on it: [AGENTS.md](AGENTS.md), [CONTRIBUTING.md](CONTRIBUTING.md), [STYLE.md](STYLE.md) and
  [docs/PITFALLS.md](docs/PITFALLS.md).
