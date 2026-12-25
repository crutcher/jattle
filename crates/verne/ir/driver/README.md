# ir_driver_unproved: Julia's lowered code read by ir, for the differential test

Reads lines of standard input, each a program's lowered code as Julia 1.14 makes it, and answers each
code as [`ir`](..) checks and shows it, for [`tools/python/difftest.py`](../../../../tools/python/difftest.py)
`ir` (#1905).

## Running it

`bazel build //crates/verne/ir/driver:ir_driver_unproved`, then lines on standard input:

- `code W`: the wire `W` (its bytes in hex), the codes of one program in the form
  [`tools/julia/difftest/ir.jl`](../../../../tools/julia/difftest/ir.jl)'s `wire` writes (its grammar is
  there): each top-level statement's `CodeInfo`, then the method bodies it defines. For each code, in hex:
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

## How it is checked

`responds_as_recorded` (`src/tests.rt`, `bazel test //crates/verne/ir/driver:ir_driver_test_unproved`)
checks the driver's pure core, `respond`, on recorded wires: a call, its round trip through xir, a slot
assigned, `isdefined`, a refused code, a lowering error, a code `well_formed` refuses, and a wire that
doesn't read. `difftest.py ir` is the check of `ir` itself.

What it doesn't cover: what `ir` models differently from Julia's statements is refused, not compared. That is mainly
definitions: `ir`'s `declare_function`, `define_method`, `declare_type` and `declare_struct` each stand
for several of Julia's statements, which take a module, a line or a `CodeInfo` as an operand. On 1000
generated programs (seed 1), 3597 codes are compared (24,353 statements) and 3799 refused, all for those
operands.
