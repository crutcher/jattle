# The intrinsics against rc1

`run.sh SEED [SCALE [MODE [JULIA]]]` builds a fuzzer on `src/intrinsics.rt`, has rc1 write its image and every case with its answer,
asks the kernel the same and writes a table. Files go to `$OUT`. At the default scale, 0.25, a run takes about a minute.

| file | what it is |
|---|---|
| `gen.jl` | rc1's side: the inputs, and each answer from an `@noinline` function that reads its operands from `Ref`s |
| `fuzz.rt` | the kernel's side, the body of its `main.rt`: compares types, bytes and exceptions with their texts |
| `types_stub.rt`, `stubs.rt` | stand-ins for the other parts of `K`, so that only the intrinsics are built. A new part of `K` needs one |
| `table.awk` | one line a row from the fuzzer's `GROUP` lines |

Compiled code decides where it and the interpreter differ. What that means, as measured on this machine (x86-64 with `fma` and
`f16c`, no AVX-512; another CPU may answer differently out of range):

- `Bool` is a one-bit integer: `slt_int(true, false)` and `sext_int(Int64, true) == -1`.
- Division traps as `idiv` does: `typemin ÷ -1` throws `DivideError` at 8, 16, 32 and 64 bits and gives `typemin` at other widths.
- `fptosi` out of range is what `cvttsd2si`, libgcc, Julia's `__fixhfti` or LLVM's expansion leave, by width.
- `muladd_float` is fused for `Float32` and `Float64`, and rounds twice for `Float16` and `BFloat16`.
- A second NaN operand of `min_float` or `max_float` gets the first operand's sign ored or anded in.

The kernel gives up, by name, where rc1's bits are undefined or depend on the code around the call: a zero divisor on `Bool` or above
128 bits; a `fptosi` above 128 bits whose shift reaches the width; a `_fast` comparison, minimum or maximum of a NaN; `neg_float`,
`abs_float` and `copysign_float` of a `BFloat16` NaN. `FAST_ALL=1` also asks the `_fast` ones about NaNs and infinities.

## rc1's C functions

`intrinsic_runtime` answers as `runtime_intrinsics.c` does, which rc1 calls from interpreted top-level code and through an
intrinsic's value (`MODE` `c`; `cross` shows what differs from compiled code). Where it differs:

- `Bool` has 8 bits and a result keeps the lowest: `ctlz_int(true)`, shifts, comparisons, checked operations, casts.
- `typemin ÷ -1`: 8 and 16 bits wrap; 32 and 64 throw; other widths throw for the quotient and give 0 for the remainder.
  A zero divisor throws at every width.
- `fptosi` and `fptoui` give the integer part's low bits, and 0 for a NaN or an infinity.
- `muladd_float` rounds twice. `Float64`'s `fma_float` is openlibm's, ported with its two inexact corners.
- NaNs: `ceil`, `floor`, `trunc` and `rint` keep a `Float32` or `Float64` one as it is; `min_float` and `max_float` quiet the
  first; `neg`, `abs` and `copysign` quiet a 16-bit one; narrow `fma_float` takes the operands' NaN in gcc's order.

It gives up in one place: a checked addition or subtraction on `Bool` whose byte in rc1 is `0x02` or `0xff`.
