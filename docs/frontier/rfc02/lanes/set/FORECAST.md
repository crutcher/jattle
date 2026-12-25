# Forecast for the 30, written 2026-12-25 11:50 UTC

Written after reading `SET.md` and `set.jl`, before the translator or the engine has run on any of them, and before any time was measured. Unchanged since.

**In blocks:** at least a part of the loop's work goes through instructions on columns. **In order:** it can be expressed, but every turn needs the last one, so no block exists. **No:** refused.
**Ratio:** Julia's time over the engine's, one core of the M2 Max, n = 4,096. Above 1 the engine is faster.

| Loop | Translated | Ratio | Why |
|---|---|---|---|
| InsertionSort | in blocks (the inner loop) | 0.3 | 30 shifts a turn: too short |
| SearchSorted | in blocks | 1.0 | ten halvings, each a load that waits for the last; gathers are as slow for us |
| WelfordVar | half: the mean in order | 0.6 | the division's latency hides part of our dispatch |
| Correlation | in blocks | 0.2 | `Float32` sums that Julia vectorizes |
| PNorm | in blocks | 3 | `x^3.0` is a costly call |
| GenericLU | in blocks (inner loops) | 0.2 | rows of 1 to 23 |
| TridiagonalLDLt | in order | 0.6 | |
| CalendarDays | in blocks | 0.6 | divisions by constants, which Julia turns into multiplications |
| Sha1Blocks | in order | 0.15 | |
| FindTrueBits | in order | 0.2 | |
| CollatzMemo | no | – | a table that later turns read, inside `while` loops |
| NBodyGravity | in blocks | 1.7 | a sum in order keeps Julia scalar; we sum one lane a body |
| Histogram | in blocks, the counts in order | 1.0 | |
| SobelFilter | in blocks | 1.4 | `round(Int, …)` can throw, so Julia stays scalar |
| GameOfLife | in blocks | 1.1 | `mod1` divides |
| SorSweep | in order | 0.25 | |
| LorenzRK4 | in order | 0.3 | |
| BlackScholes | in blocks | 2.5 | `log` and `exp` |
| Levenshtein | in order | 0.2 | |
| ChiSquareTest | in blocks | 2.5 | loops with exits, divisions, `log` |
| MovingAverageGaps | in order | 0.4 | |
| PrimeSieve | in blocks (inner loop) | 0.6 | one store a turn |
| BesselTable | in blocks (frames) | 1.2 | `sin` and `cos` in a recursion, but only 21 elements |
| CoprimePairs | in blocks | 1.3 | Euclid's divisions overlap across lanes |
| QuickSort | no | – | recursion that writes the shared array |
| LogisticSGD | no | – | allocates in the loop, and each turn needs the last |
| ResistorTolerance | in blocks | 2 | divisions and throws |
| ParseIntegers | no | – | `push!`, UTF-8, a state machine |
| BilinearSample | in blocks | 0.8 | four gathers |
| RealizedVolatility | in blocks | 1.7 | `log`, then two sums in order |

- **Translated to blocks: 19 of 30** (between 15 and 21). In order only: 7. Refused: 4.
- **Wins (1.05 or more): 9 of 30** (between 6 and 11). The kill line is 7.5, so this can go either way.
- **All bits equal** once it works. The likeliest cause of a difference: NaN bits, or the order of a sum that LLVM was allowed to change (`Correlation`).
- **Sealed 12: 7 to blocks, 3 wins.**
- **What is likeliest to go wrong:** loops over 64 rows. A block of 64 lanes pays the dispatch eight times as often as one of 512.
- **Size:** 1,200 lines of translator, 900 lines of engine.
