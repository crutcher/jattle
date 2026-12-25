# The pool: 42 loops of ordinary numeric Julia

16 are cut out of Julia 1.14.0-rc1's own sources, 26 are textbook and everyday kernels, written as a
competent user writes them before any profiling. The loops are in `pool.jl`: one module for each,
with `f`, `args(n)` and, where the loop can throw, `bad(n)`. The result of a run is what `f`
returns together with the arguments that it changes. `check.jl` checks them all.

A time per element is the time of `f(args(n)...)` divided by the number of elements in the column
"element"; where it isn't exactly n, the column says how many there are.

Features: **calls** (math functions or the user's own), **exit** (`break`, `continue` or `return` out
of the middle), **throw** (can throw for bad data; `bad` makes it do so), **while**, **nested**,
**struct** (small structs, complex numbers, tuples), **int** (integer or bit work), **reduction**
(into a scalar), **carried** (a turn needs the result of the last one, other than a plain reduction),
**recursion**, **2d** (matrices), **small** (`Float32`, `Bool`, or integers under 64 bits), **alloc**
(allocates in the loop).

| name | what it is | source | features | element | throws |
|---|---|---|---|---|---|
| `InsertionSort` | insertion sort of floats, for a short vector | base/sort.jl:836; `lo` and `hi` are arguments | exit, while, nested, carried | one shift in the inner loop, about n; 128 numbers at n = 4096 | no |
| `SearchSorted` | binary search in 1000 edges, for every element | base/sort.jl:184, with a loop around it | calls, while, nested | one search of 9 or 10 halvings | no |
| `WelfordVar` | variance by Welford's updates, over any iterable | Statistics/src/Statistics.jl:214; the branch for an unknown mean | while, reduction, carried | one number | no |
| `Correlation` | Pearson correlation around given means, `@simd` | Statistics/src/Statistics.jl:714; as it is | reduction, small | one pair | no |
| `PNorm` | p-norm for p = 3, with the test for overflow | LinearAlgebra/src/generic.jl:623; without `missing` | calls, reduction | one number (a maximum and a power) | no |
| `GenericLU` | LU factorization with row pivoting | LinearAlgebra/src/lu.jl:211; one kind of pivoting, no LU object | nested, carried, 2d | one update of the trailing matrix, about n; order 24 at n = 4096 | no |
| `TridiagonalLDLt` | LDLᵀ factorization of a tridiagonal matrix | LinearAlgebra/src/ldlt.jl:117; takes the two diagonals | throw, carried | one row | `ZeroPivotException` (own) |
| `CalendarDays` | year, month and day of day numbers | Dates/src/accessors.jl:5, with a loop around it | calls, struct, int | one day number | no |
| `XoshiroFill` | fill a vector with uniform random floats | Random/src/Random.jl:280 and Xoshiro.jl:250, 293; own struct for the state | calls, struct, int, carried | one random number | no |
| `Sha1Blocks` | SHA-1 of a message, block by block | SHA/src/sha1.jl:14; arrays instead of a context and a pointer | calls, nested, int, carried, small | one round; 80 for each block, 80·⌈n/80⌉ in all | no |
| `SparseMatVec` | sparse matrix (CSC) times vector | SparseArrays/src/matmul.jl:199; one right-hand side, plain vectors | nested | one stored entry, about n; 0 to 10 in a column | no |
| `FindTrueBits` | indices of the true bits of a `BitVector` | base/bitarray.jl:1692; one dimension | exit, while, nested, int, carried | one true bit, about n, among 8n bits | no |
| `Utf8Length` | number of characters in UTF-8 bytes | base/strings/string.jl:617; only for a `String` | exit, while, nested, int, reduction, carried, small | one byte, n to n + 3 | no |
| `InvPerm` | inverse of a permutation, checked on the way | base/combinatorics.jl:286; as it is | throw, int | one element | `ArgumentError` |
| `CollatzMemo` | longest Collatz chain, with a table | test/euler.jl:214; as it is | while, nested, int, carried | one starting number (2 to 3 steps on average) | no |
| `FisherZ` | `atanh` of every correlation | base/special/hyperbolic.jl:261, with a loop around it | calls, throw, small | one number | `DomainError` |
| `Mandelbrot` | escape times over a grid | textbook: Mandelbrot set | calls, exit, nested, struct, 2d | one pixel, about n; 0 to 80 iterations, 24 on average | no |
| `NBodyGravity` | accelerations of all bodies by direct sums | textbook: n-body, softened gravity | calls, exit, nested, struct | one pair of bodies, about n | no |
| `KMeansAssign` | nearest of 5 centers for every point | textbook: Lloyd's k-means, first half | nested, reduction, 2d, small | one point (15 squared differences) | no |
| `Histogram` | counts in 30 bins, skips NaN and outliers | everyday: histogram | exit | one number | no |
| `MatMul` | matrix product by three loops | textbook: matrix product | nested, reduction, 2d | one product, about n; order 16 at n = 4096 | no |
| `SobelFilter` | edge strength of a gray image | textbook: Sobel filter | nested, int, 2d, small | one pixel, about n | no |
| `GameOfLife` | one generation on a torus | textbook: Conway's life | calls, exit, nested, int, 2d, small | one cell, about n (8 neighbours) | no |
| `SorSweep` | one relaxation sweep for Poisson's equation | textbook: successive over-relaxation | nested, reduction, carried, 2d | one grid point, about n | no |
| `LorenzRK4` | a path of the Lorenz system | textbook: classic Runge-Kutta steps | calls, struct, carried | one time step (4 slopes) | no |
| `KeplerNewton` | eccentric anomaly of every orbit | textbook: Newton's method for Kepler's equation | calls, exit, throw, nested | one orbit; 2 to 9 Newton steps, 4.6 on average | `DomainError`, `ErrorException` |
| `BlackScholes` | prices of a book of options | textbook: Black-Scholes, normal distribution by Abramowitz and Stegun 26.2.17 | calls, struct, reduction | one option | no |
| `Levenshtein` | edit distance of two strings | textbook: dynamic programming over a table | nested, int, carried, 2d | one cell of the table, about n; two strings of 64 at n = 4096 | no |
| `IsingMetropolis` | Metropolis flips in the 2D Ising model | textbook: Monte Carlo, xorshift generator | calls, int, carried, 2d, small | one attempted flip | no |
| `ChiSquareTest` | p-values of chi-square statistics | textbook: Numerical Recipes 6.2, incomplete gamma function | calls, exit, throw, nested | one p-value; 1 to 33 terms, 10 on average | `DomainError` |
| `MovingAverageGaps` | exponential moving average, holds over gaps | everyday: time series | exit, carried, small | one sample | no |
| `TrackLength` | length of a path on the globe | everyday: haversine distance | calls, struct, reduction | one leg | no |
| `PrimeSieve` | sieve of Eratosthenes | textbook: prime numbers | exit, nested, int | one number up to n (1.6 to 2.1 crossings out) | no |
| `BesselTable` | table of J₀ from its integral | textbook: adaptive Simpson, recursive, with a closure | calls, recursion | one value of the integrand, about n, 200·⌈n/200⌉; 180 to 220 in an integral | no |
| `CoprimePairs` | π from the share of coprime pairs | textbook: recursive Euclid | calls, nested, int, reduction, recursion | one pair, about n; 4.6 calls on average | no |
| `QuickSort` | quicksort of integers, recursive | textbook: Hoare, as in Julia's microbenchmarks | while, nested, int, carried, recursion | one number; about log₂ n turns of the inner loops | no |
| `LogisticSGD` | one epoch of logistic regression | everyday: stochastic gradient descent, with slices and dots | calls, carried, 2d, alloc | one observation (row) of 4 features | no |
| `ResistorTolerance` | bounds of a loaded voltage divider | everyday: interval arithmetic | calls, throw, struct | one circuit (5 inverses, 2 products, 2 sums) | `DomainError` |
| `ParseIntegers` | integers of a comma-separated text | everyday: parser over characters, `push!` | throw, int, carried, alloc | one character | `ArgumentError` |
| `RecursiveFFT` | fast Fourier transform | textbook: Cooley-Tukey, recursive, with slices | calls, struct, recursion, alloc | one point of N, the next power of two; N/2·log₂ N butterflies | no |
| `BilinearSample` | image values between the pixels | textbook: bilinear interpolation | calls, throw, 2d, small | one point | `BoundsError` |
| `RealizedVolatility` | volatility from the logs of the returns | everyday: finance | calls, throw, reduction | one return | `DomainError` |
