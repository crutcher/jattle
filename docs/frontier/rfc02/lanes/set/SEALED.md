# SEALED: 12 of the 42 loops of the pool

Drawn by `split.jl` with seed 20261225; the loops are in `sealed.jl`.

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
| `XoshiroFill` | fill a vector with uniform random floats | Random/src/Random.jl:280 and Xoshiro.jl:250, 293; own struct for the state | calls, struct, int, carried | one random number | no |
| `SparseMatVec` | sparse matrix (CSC) times vector | SparseArrays/src/matmul.jl:199; one right-hand side, plain vectors | nested | one stored entry, about n; 0 to 10 in a column | no |
| `Utf8Length` | number of characters in UTF-8 bytes | base/strings/string.jl:617; only for a `String` | exit, while, nested, int, reduction, carried, small | one byte, n to n + 3 | no |
| `InvPerm` | inverse of a permutation, checked on the way | base/combinatorics.jl:286; as it is | throw, int | one element | `ArgumentError` |
| `FisherZ` | `atanh` of every correlation | base/special/hyperbolic.jl:261, with a loop around it | calls, throw, small | one number | `DomainError` |
| `Mandelbrot` | escape times over a grid | textbook: Mandelbrot set | calls, exit, nested, struct, 2d | one pixel, about n; 0 to 80 iterations, 24 on average | no |
| `KMeansAssign` | nearest of 5 centers for every point | textbook: Lloyd's k-means, first half | nested, reduction, 2d, small | one point (15 squared differences) | no |
| `MatMul` | matrix product by three loops | textbook: matrix product | nested, reduction, 2d | one product, about n; order 16 at n = 4096 | no |
| `KeplerNewton` | eccentric anomaly of every orbit | textbook: Newton's method for Kepler's equation | calls, exit, throw, nested | one orbit; 2 to 9 Newton steps, 4.6 on average | `DomainError`, `ErrorException` |
| `IsingMetropolis` | Metropolis flips in the 2D Ising model | textbook: Monte Carlo, xorshift generator | calls, int, carried, 2d, small | one attempted flip | no |
| `TrackLength` | length of a path on the globe | everyday: haversine distance | calls, struct, reduction | one leg | no |
| `RecursiveFFT` | fast Fourier transform | textbook: Cooley-Tukey, recursive, with slices | calls, struct, recursion, alloc | one point of N, the next power of two; N/2·log₂ N butterflies | no |
