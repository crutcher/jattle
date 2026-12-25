# The 42 loops: bits, and Julia's time over the engine's

One core of the M2 Max, five rounds, medians, Julia as written. Above 1 the engine is faster; bold from 1.05. A star: the two twins are more than 3% apart.
**Columns:** share of the estimated cost that is work on columns, for each loop nest; the rest goes lane by lane. *In order* means no block at all. Made by `mac/summary.py` from `check*.txt`, `time*.txt` and `share.txt`.

## The 30

Same bits: 26 of 30. At least 1.05: 4 at n = 4,096, 6 at n = 65,536.

| Loop | Bits | n = 4,096 | n = 65,536 | Forecast | Columns | Why |
|---|---|---|---|---|---|---|
| PNorm | same | **1.72** | **1.89** | 3 | 15%  15%  72%  42% | `x^3.0` is a costly call; its polynomial runs on columns |
| CoprimePairs | same | 0.65 | **1.37** | 1.3 | 87% | Euclid's divisions overlap across lanes; at 4,096 a block has only 45 lanes |
| ChiSquareTest | same | **1.17** | **1.19** | 2.5 | 90% | series with an exit, divisions and `log` |
| SearchSorted | same | **1.14** | **1.14** | 1.0 | 93% | Julia mispredicts the halving's branch; lanes don't branch |
| BlackScholes | same | **1.09** | **1.08** | 2.5 | 86% | `log` and `exp` on columns; most of the gain is eaten by loads and stores between instructions |
| RealizedVolatility | same | 1.04 | **1.06** | 1.7 | 50% | `log` on columns, then two sums in order |
| ResistorTolerance | same | 0.99 | 1.04 | 2 | 38%  86% | eight divisions a turn overlap in Julia's loop too |
| GameOfLife | same | 0.64 | 0.92 | 1.1 | 82% | nine loads a cell by index |
| CalendarDays | same | 0.89 | 0.90 | 0.6 | 90% | divisions by constants, which Julia turns into multiplications |
| PrimeSieve | same | 0.18* | 0.55 | 0.6 | 21%  17% | one store a turn |
| BilinearSample | same | 0.53 | 0.55 | 0.8 | 38%  90% | four loads by index |
| NBodyGravity | same | 0.40 | 0.54 | 1.7 | 86% | Julia's out-of-order core overlaps the divisions by itself |
| BesselTable | same | 0.25 | 0.33 | 1.2 | 58% | the recursion runs in frames, but `sin` and `cos` have many branches |
| SobelFilter | same | 0.19 | 0.31 | 1.4 | 75% | eight loads a pixel, short rows |
| TridiagonalLDLt | same | 0.25 | 0.25 | 0.6 | 2% | each turn needs the last |
| WelfordVar | same | 0.14 | 0.14 | 0.6 | 8% | each turn needs the last |
| InsertionSort | same | 0.08 | 0.12 | 0.3 | 29% | about 30 shifts a turn, each needs the last |
| SorSweep | same | 0.07 | 0.09 | 0.25 | 5% | each turn needs the last |
| LorenzRK4 | same | 0.08 | 0.08 | 0.3 | 1% | each turn needs the last |
| MovingAverageGaps | same | 0.08 | 0.08 | 0.4 | 7% | each turn needs the last |
| GenericLU | same | 0.04 | 0.07 | 0.2 | 34% | rows of 1 to 23 elements |
| Histogram | same | 0.05 | 0.06 | 1.0 | 21%  17% | counts are stored one by one |
| Sha1Blocks | same | 0.01 | 0.01 | 0.15 | 0% | each turn needs the last |
| FindTrueBits | same | 0.00 | 0.00* | 0.2 | 38%  10% | each turn needs the last |
| CollatzMemo | same | 0.00* | 0.00* | – | 21%  4%  5% | a table that later turns read: blocks of one lane |
| Levenshtein | same | 0.01 | 0.00 | 0.2 | 21%  33%  47%  78% | each cell needs its left neighbour |
| Correlation | no | – | – | 0.2 | – | refused: a sum of floats under `@simd`, whose order Julia leaves open |
| QuickSort | gives up | – | – | – | – | refused while running: its recursion stores, so its calls may not share a frame |
| LogisticSGD | no | – | – | – | – | refused: exchanges and allocates arrays between turns |
| ParseIntegers | no | – | – | – | – | refused: `push!`, strings, and an error text made in the loop |

## The 12 that were sealed until the translator was frozen

Same bits: 10 of 12. At least 1.05: 0 at n = 4,096, 2 at n = 65,536.

| Loop | Bits | n = 4,096 | n = 65,536 | Columns | Why |
|---|---|---|---|---|---|
| Mandelbrot | same | 0.77 | **1.40** | 72% | each step waits for the last, so Julia can't overlap; lanes do. At 4,096 a row has only 64 lanes |
| KMeansAssign | same | 1.04 | **1.05** | 64% | 15 squared differences a point |
| RecursiveFFT | same | 0.99 | 0.98* | 80% | no test: only the outermost call's loop ran in the engine |
| FisherZ | same | 0.58 | 0.75 | 72% | `atanh` in `Float32` branches |
| TrackLength | same | 0.66 | 0.66 | 80% | `sin`, `cos`, `asin` with many branches |
| KeplerNewton | same | 0.64 | 0.64 | 38%  88% | `sin` and `cos` with many branches |
| InvPerm | same | 0.08 | 0.09 | 21%  6% | stores by index that later turns read |
| MatMul | same | 0.03 | 0.09 | 40% | Julia's inner loop is vectorized; rows of 16 |
| SparseMatVec | same | 0.02 | 0.05 | 5% | columns of 0 to 10 entries |
| IsingMetropolis | same | 0.03 | 0.05 | 20%  14% | the random generator's state goes from turn to turn |
| XoshiroFill | no | – | – | – | refused: a mutable struct for the state |
| Utf8Length | no | – | – | – | refused: an error inside the translator |
