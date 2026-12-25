# A vector loop of the engine makes its lanes' moves at once

## Forecast

Written after reading the engine's loop, `Together` and the contracts of Rattle's `core::simd`, and before the first line of code or proof. Left as it was.

- **The loop, once:** 60 lines of spec, contract and proof (30 to 120). **Each further instruction:** 8 lines (4 to 25). So the kill test (over 60 lines for one instruction) won't fire. I give that 85%.
- **The tie to `Together`:** 60 to 100 lines, once, for any lane function. A register instruction fits as one private move for each lane. Loads and stores need a round for each operand.
- **Likeliest failure:** not the loop, but floats. (1) The cast between `Simd<u64, 8>` and `Simd<f64, 8>` has a contract in `core`, but it is private there, so this crate has to prove its own `transmute`, or go lane by lane (35% that it can't be proved in the time). (2) Rattle
  leaves the bits of a NaN open, so for floats `d[l] = f(a[l], b[l], c[l])` is false as an equation of words. It can hold only up to a NaN's bits (90%).
- **Second likeliest:** slices of a `&mut [u64]` (`&mut d[q .. q + 8]`) leave `take` and `drop` goals that the tactic doesn't close: 20 of the 60 lines.
- **All four instructions with 8-lane vectors, checked to a verdict:** 65%. One lane at a time: 90%.
