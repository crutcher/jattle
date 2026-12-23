# Quick fix 03: rewrite #793; Julia 1.14's float powers are Julia code, not libm and not per-product rounding

*Issue draft (an edit to #793's body), not filed. Checked 2026-12-23 against Julia 1.14.0-rc1's source and #793's body; the `muladd` facts are from RFC 08's review. Source: RFC 08, with its review's additions. Labels: `area:eval`, `conformance`.*

## Problem

#793 says `^(::Float64, ::Integer)` is `power_by_squaring` and "rounds after every product", and
`^(::Float64, ::Float64)` is "libm's `pow`", correctly rounded within 1 ulp. Neither holds in 1.14:

- `^(::Float64, ::Integer)` (`base/special/pow.jl:58`) calls `pow_int` and then `pow_body(x, n)`
  (`pow.jl:126`), compensated arithmetic with FMA steps; large exponents go through
  `pow_large_int` (`pow.jl:72-84`).
- `^(::Float64, ::Float64)` (`pow.jl:7`) calls `pow_body(x, y)` (`pow.jl:99`), Julia code. Base makes no
  `ccall` to libm for it.
- On 1.14.0-rc1, `1.1^30` (non-literal exponent) is `17.449402268886452`; thirty rounded products give
  `17.449402268886445`. A spec that rounds after every product prints a different last digit.
- A literal exponent lowers to `Base.literal_pow` (`base/intfuncs.jl:453`). Exponents from -2 to 3
  are plain products or `inv` (`intfuncs.jl:470-475`); any other literal exponent on a float calls
  `x^p` (`intfuncs.jl:478`), the path above, so the literal `1.1^30` also prints `…452`. `pow_body`
  keeps `n == 3` as `x*x*x` "for compatibility with `literal_pow`" (`pow.jl:130`).
- "`pow_body` with FMA" doesn't say enough either. `muladd` leaves fusion to the compiler, site by site
  (its docstring, `base/math.jl:1266-1284`), and rc1's compiled `pow_body(x, n)` leaves its final
  `muladd(x, y, err)` (`pow.jl:151`) unfused: the other arm of its `ifelse` computes `x*y`, LLVM merges
  the two products, and the merged one loses `contract`, at `-O0` too. A model with that one site
  unfused matches rc1 bit for bit on 10^6 inputs; with every `muladd` fused, 128,078 (12.8%) differ
  (RFC 08's review, `docs/frontier/reviews/08/pow_model.py` on branch `review/rfc-08`).
- The result isn't correctly rounded: `v^7` misses correct rounding on 4,868 of 20,000 inputs (the same
  review).

## Fix

Rescope #793: (1) literal powers through `literal_pow`, whose small cases are plain products; (2)
`pow_body` for integer exponents, transcribed from `pow.jl` with its provenance, each `muladd` written as
`fma` or as `*` then `+` as rc1 compiles that site (the final one, `pow.jl:151`, unfused), and checked by
a bit sweep against rc1 on `pow_model.py`'s inputs; (3) the float form the same way, its `muladd` sites
measured first. Drop "correctly rounded": Julia's functions aren't, and Verne's shortest-digit printing
shows the last bit.

## Done when

#793's body describes 1.14's algorithms and which `muladd` sites are fused, and its checks include
`1.1^30`, a literal-exponent case, and the 10^6-input sweep.
