# A Julia-bug candidate: `x^n` at `n = -1` isn't `x^-1`

Checked 2026-12-23, by RFC 08's catch-up with the Julia bug tracker (#245). **Not filed.** The Julia patches
work has it as a note beside #917, and decides whether it goes anywhere.

| | |
|---|---|
| Kind | Rounding: the last bit, near the bottom of the normal range |
| Affects | 1.10.11, 1.11.9, 1.12.6, 1.13.5, 1.14.0-rc1 and the 2026-12-23 nightly, with the same counts. Not a regression |
| Source | `base/special/pow.jl:131-137` and `:149-151`, `pow_body(::Float64, ::Integer)`, at `v1.14.0-rc1` |
| Upstream | No report found (searched 2026-12-23: `literal_pow`, `pow_body`, `inv` and "subnormal") |
| Second count | The patches work, on its own inputs: 5,039 of 19,960,568 differ, by at most 1 ulp, only where `1/x` is below about 1.5e-303 (below, Two counts) |
| Reproducer | [`probes/pow_inv.jl`](probes/pow_inv.jl); output in [`out/pow_inv.txt`](out/pow_inv.txt) |

```julia
julia> x = 1.4413491164640954e307; n = -1;

julia> x^-1        # the literal: inv(x), the nearest Float64
6.937944378480565e-308

julia> x^n         # the same exponent, known only at run time
6.937944378480566e-308
```

## What differs

A literal `x^-1` lowers to `Base.literal_pow`, which is `inv(x)` (`base/intfuncs.jl:479`). With the exponent
in a variable, `x^n` calls `pow_body`, which adds a correction to `inv(x)`.

| 10^6 inputs a row, seed 793 | Differ | Of those, not the nearest `Float64` |
|---|---|---|
| Random bit patterns | 247 | `x^n`: all 247. `inv(x)`: none |
| `x` from 1/4 to 4 | 0 | |
| `x` from 2^969 to 2^1024 | 8,883 | `x^n`: all 8,883. `inv(x)`: none |
| `x` from 2^1022 up, where `1/x` is subnormal | 0 | |

- `inv(x)` is one IEEE division, so it is always the nearest `Float64`. `x^n` is up to 0.75 ulp from the exact
  value, where the nearest is at most 0.5.
- Every difference has `1/x` normal and small: from 2^-1021 up to about 2^-1007. Half of them are in the
  lowest of those binades, and each binade above has about half as many.
- The other exponents that `literal_pow` treats apart (-2, 0, 1, 2, 3) agree with the run-time ones on every
  input on 1.14. Up to 1.13.5, 2 differs too, on 123 of the random bit patterns. `Float16` (all bit patterns)
  and `Float32` (10^6) agree at -1 too: they compute in a wider type.

## Two counts

The patches work drew 19,960,568 random `x` with `x` and `1/x` both normal: 5,039 differ, 252 per 10^6. The first row
above has 247 of 10^6, where chance alone moves the count by about 16, so the two agree. The larger one is the
better figure.

- **They look like the same kind of sample.** 99.8% of random bit patterns have both `x` and `1/x` normal, so
  19,960,568 is what about 20 million patterns leave (**[inferred]** from the count). No other pattern differs.
- **The range agrees.** Theirs reaches `1/x` = 1.5e-303, about 2^-1006. The third row here reaches 2^-1008.
- **Which one is wrong agrees.** In a smaller sample of theirs, `inv(x)` was the nearest `Float64` every time and
  `x^n` was the wrong one, in 75 cases each on 1.11.9, 1.13.5, rc1 and the build with #917's fix.

## Cause

`pow_body` keeps the error of `inv(x)` in `xnlo = -fma(x, rx, -1.) * rx`, and adds it at the end. The error is at
most half an ulp of `rx`, so when `rx` is just above 2^-1021, the error is subnormal, and only a bit or two of it
can be stored. It can round up to exactly half an ulp of `rx`. Adding that is a tie, which moves `rx` to its
neighbour whenever `rx` is odd. For larger `rx` the error keeps enough bits, and adding it changes nothing.

The last step isn't the cause. At `n = -1`, `y` is 1, so `x*y` is exact, and #917's fix (`fma` there) leaves all
the differences.

## A fix, if one is wanted

`n == -1 && return rx`, beside the line for `n == -2` that keeps `x^-2` equal to its literal (`:133`). Not
written or tested. Whether #917's patch will include it is undecided, so RFC 08 describes Julia without it.

## What Verne does

Nothing yet: `^` on floats is #793's. A Verne that copies Julia needs both paths, `inv` for the literal and
`pow_body` for the variable. The spike (`pow/`) has the second: its spec takes `n = -1` through `pow_body`, and it
gives rc1's bits. RFC 08's reference is Julia unpatched, so the difference is copied, not declared.
