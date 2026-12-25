# The intrinsics against rc1

`run.sh SEED [SCALE [JULIA]]` builds a fuzzer on `src/intrinsics.rt`, has rc1 write its image and every case with its answer, asks the
kernel the same and writes a table. Files go to `$OUT` (the image is 104 MB and the cases 76 MB at scale 1, which takes about a minute).

| file | what it is |
|---|---|
| `gen.jl` | rc1's side: the inputs, and each answer from compiled code (an `@noinline` function that reads its operands from `Ref`s) |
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
