# ir_driver_unproved: Julia's lowered code read by ir, for the differential test

Reads lines of standard input, each a program's lowered code as Julia 1.14 makes it, and answers each
code as [`ir`](..) checks and shows it, for [`tools/python/difftest.py`](../../../../tools/python/difftest.py)
`ir` (#1905).

## Running it

`bazel build //crates/verne/ir/driver:ir_driver_unproved`, then lines on standard input:

- `code W`: the wire `W` (its bytes in hex), the codes of one program in the form
  [`tools/julia/difftest/ir.jl`](../../../../tools/julia/difftest/ir.jl)'s `wire` writes (its grammar is
  there): each top-level statement's `CodeInfo`, then the method bodies it defines, with Julia's runs of
  statements for a definition written as `ir`'s definition statements (below). For each code, in hex:
  `code ok` (or `code ill` where `ir::well_formed` refuses it), then its statements as `ir`'s `Show`
  writes them, one a line; `code refused` for one with a form `ir` has no model of; `error` where lowering
  stopped. `error` (a program that doesn't parse) and `empty` (no codes) are answered as they are, and
  a wire that doesn't read is `malformed`.
- `xcode W`: the same, each code first taken into xir and back (`xir::embed`, then `xir::erase`);
  `code roundtrip` where that changes its arguments, slots, statements or verdict.

difftest.py's cases are programs: before the driver reads them, it asks the Julia oracle for each
program's wire (`ir_wires`), and the oracle answers the case itself from Julia's own `CodeInfo`s with
irshow.jl's printer. So a difference is one of: `ir`'s printer and irshow.jl's disagree (which
tools/python/ir_parity.py relies on not happening), `ir`'s `well_formed` refuses code Julia lowered, or
xir's round trip loses something.

Julia lowers a definition to a run of statements that take the module, a line or a `CodeInfo` as
operands, which `ir` has no operands for. `ir` has one statement for each such run, and ir.jl's
`definitions` puts it in place of the run before the code is written, renumbering what is left (#1909).
That is a stated relation, not an identity, and ir.jl lists its rules:

- a method's signature `svec`s and `define_method` are `define_method f(T…) body #k`;
- `Core.define_method(Main, :f)` is `declare_function f`;
- an abstract type's run is `declare_type A <: S`;
- a struct's run, up to its `declare_const`, is `declare_struct P <: S {fields}(T…)`, and the line
  argument of the `Base._defaultctors` call after it is dropped;
- the type of a closure that captures nothing is `declare_struct T <: Core.Function {}()`;
- `get_binding_type`, the conversion and `setglobal!` are `Main.x = v`;
- `Core.declare_global(Main, :x, b); latestworld` is dropped.

These are the statements verne's lowering writes for the same definitions (crates/verne/lower). Verne's
lowering differs in two ways: it writes a struct's constructors itself, where Julia calls
`Base._defaultctors`, and it uses a `Main` global as an operand without reading it first. Every kept
statement still comes from Julia's code, and only these runs are rewritten. A code whose definitions match no rule (static parameters,
a parametric struct, a closure that captures) is refused.

## How it is checked

`responds_as_recorded` (`src/tests.rt`, `bazel test //crates/verne/ir/driver:ir_driver_test_unproved`)
checks the driver's pure core, `respond`, on recorded wires: a call, its round trip through xir, a slot
assigned, `isdefined`, a refused code, a lowering error, a code `well_formed` refuses, a method and its
function, an abstract type and a mutable struct (each also through xir), a method whose argument type is
a `Main` global as it is (`ill`), and a wire that doesn't read. `difftest.py ir` is the check of `ir`
itself, and its regressions have a program for each definition rule above and one of each refused kind.

Coverage: on 1000 generated programs (seed 1), all 7381 codes are compared (53,829 statements), none
refused. Before the definition rules (#1909), 3597 were compared and 3799 refused.

What it doesn't cover:
- definitions the generators don't write: methods with static parameters, parametric structs, closures
  that capture, `const`. These are refused.
- code `well_formed` should refuse: Julia's code is always well formed. #1910 is that check.
