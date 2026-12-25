# Log of `yardstick`

The question: how many programs that nobody of us chose does the definition of Julia (`../definition`) get right?

## Forecast (written before any count; unchanged since)

Of the programs that ended or stopped: `tests/conformance/run` 75% as rc1; the examples of `Base`'s documentation 50%, since most show an array or a
type, and printing a type stops; all together **55% as rc1, 43% stop, 2% differ**. Without the stop at printing types: 75% as rc1. A tenth can't be wrapped.
Reached: 230 of the 310 written primitives, 85% of the step's cases.

## How it counts

A program is *right* only if two things hold. The checker says that the wrapped program ends and writes as the same wrapped program does in rc1; and the bytes that
the definition wrote are the bytes that rc1 (x86) wrote when it ran the untouched file. Addresses (`0x` and 16 digits) count as equal. An example of the documentation
is cut into its inputs, and each is shown, or its error is, as a session shows it.

**Does it object?** Five altered expected answers, none accepted: a letter, a missing byte, a byte too many (verdict 4 each), another name in an error (verdict 2); and in
rc1's own answer to the untouched program, a letter and a missing byte (*wrapping*). The unaltered one beside them: verdict 1.

## Where rc1 on ARM (M2 Max) and on x86 answer otherwise

All 1,241 programs were run twice on each. Six write something else, apart from paths:
- `run/intrinsics`, `unsupported/intrinsic_top_level_profile`, `unsupported/intrinsic_value_profile`: the sign of a NaN that arithmetic makes.
- `unsupported/intrinsic_top_level_muladd`, `unsupported/intrinsic_value_muladd`: `muladd` rounds once on ARM, twice on x86.
- `iddict-0`: the order of an `IdDict`, which goes by addresses. Two runs on x86 gave the same order, so two runs don't show everything that is chance.

## Causes known before the count

- Printing a type looks through all names of `Base` (`jl_module_names`) and stops: counted apart.
- F38 of the register on `rfc02/trunk`: the definition makes up a layout for types that have none (`Vector{T}` with a free `T`, `Real`, `Tuple{Real}`), where rc1 has a null
  pointer. Programs that differ through it count as *differs*, with this cause; it isn't repaired while the count runs.
