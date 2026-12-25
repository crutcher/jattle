# bigint: proof ledger

What `bigint` claims, and how each claim stands (#369; the format is `tools/typescript/src/proof_ledger.ts`'s).

| Id | Claim | Status | Rests on |
|---|---|---|---|
| `bigint.add` | `add` is `+ℤ` | proved: `add` | `nat.add`, `nat.sub` |
| `bigint.mul` | `mul` is `*ℤ` | proved: `mul` | `nat.mul` |
| `bigint.divide` | `div`, `rem`, `div_floor`, `div_ceil` and `rem_floor` round as truncated, floored and ceiling division | proved: `divide` | `nat.divrem` |
| `bigint.to_text` | `to_text` and `from_text` are decimal text | proved: `to_text` | `nat.to_text` |
| `bigint.sign` | `sign` is the sign, `-1`, `0` or `1` (`specs.sign_of`) (#2001) | proved: `sign` | |
| `bigint.abs` | `abs` is the magnitude, as an integer | proved: `abs` | |
| `bigint.is_even` | `is_even` is whether the magnitude is even | proved: `is_even` | |
| `bigint.is_odd` | `is_odd` is whether the magnitude is odd | proved: `is_odd` | |
| `bigint.is_pow2` | `is_pow2` is `true` just when the integer is `2^k` for some `k` (`specs.Pow2`, by core's `power_of_two_test`) | proved: `is_pow2` | `nat.sub` |
| `bigint.count_ones` | `count_ones` is the ones of an integer that isn't negative, and `None` for a negative one, whose ones in two's complement don't end (`specs.ones_of`) | proved: `count_ones` | |
| `bigint.count_zeros` | `count_zeros` is the zeros of a negative integer in two's complement, the ones of `magnitude x - 1`, and `None` for one that isn't negative (`specs.zeros_of`) | proved: `count_zeros` | `nat.sub` |
| `bigint.trailing_zeros` | `trailing_zeros` is the place of the lowest one bit, the same in two's complement as in the magnitude, and `None` for 0 | proved: `trailing_zeros` | |
| `bigint.trailing_ones` | `trailing_ones` is the ones below the lowest zero bit in two's complement, `~x`'s trailing zeros (`specs.not_magnitude`), and `None` for -1 | proved: `trailing_ones` | `nat.sub` |
| `bigint.isqrt` | `isqrt` is `⌊√x⌋` (`nat`'s `root`), and `None` for a negative integer (#2001) | proved: `isqrt` | |
| `bigint.lcm` | `lcm` is the least common multiple of the magnitudes, `a / gcd a b * b`, and 0 when either is 0 | proved: `lcm` | `nat.divrem` |
| `bigint.gcdx` | `gcdx` is the gcd and Bézout's coefficients, `s·x + t·y = g`, the least pair (`specs.Gcdx`), which pins one answer: `s` is fixed modulo `magnitude y / g` and lies in a half-open window of that width (#2001) | proved: `gcdx` | `nat.divrem` |
| `bigint.invmod` | `invmod` is the inverse modulo `m`, a remainder with `m`'s sign whose product with the integer is 1 modulo `m`, and `None` just when `m` is 0 or the two aren't coprime (`specs.InvMod`) (#2001) | proved: `invmod` | `nat.divrem` |
| `bigint.powermod` | `powermod` is the power modulo `m`, a remainder with `m`'s sign congruent to `x^p`, or for a negative `p` the power of the inverse, and `None` just when `m` is 0 or `p < 0` and there is no inverse (`specs.PowMod`) (#2001) | proved: `powermod` | `nat.divrem` |
| `bigint.factorial` | `factorial` is `n!`, and `None` for a negative integer (`specs.factorial_int`) (#2001) | proved: `factorial` | `nat.mul` |
| `bigint.binomial` | `binomial` is `n` choose `k` by Pascal's rule, 0 for a negative `k`, and `(-1)^k·C(k - n - 1, k)` for a negative `n` (`specs.binomial_of`); each division of its product is exact, by `(n + 1)·C(n, k) = C(n + 1, k + 1)·(k + 1)`; it takes the shorter product, by `C(b + j, j) = C(b + j, b)` (#2222) | proved: `binomial` | `nat.divrem`, `bigint.choose_symm` |
| `bigint.choose_symm` | the symmetry `C(b + j, j) = C(b + j, b)` of Pascal's rule, and `C(n, n) = 1` | proved: `choose-symm` | |
| `bigint.ndigits0z` | `ndigits0z` is the number of digits in a base, `None` for a base in `[-1, 1]`: the steps to 0, `⌊a/c⌋` in a positive base and `cld(x, base)` in a negative one (`specs.ndigits_of`) (#2001) | proved: `ndigits0z` | `nat.divrem` |
| `bigint.ndigits` | `ndigits` is `ndigits0z`, at least `pad` (`specs.pad_digits`) | proved: `ndigits` | |
| `bigint.cmp_i64` | `cmp_i64` is the sign of `x - y` (#2001) | proved: `cmp_i64` | |
| `bigint.cmp_u64` | `cmp_u64` is the sign of `x - y` | proved: `cmp_u64` | |
| `bigint.eq_i64` | `eq_i64` is `x = y` | proved: `eq_i64` | |
| `bigint.eq_u64` | `eq_u64` is `x = y` | proved: `eq_u64` | |
| `bigint.cmp_f64` | `cmp_f64` compares exactly with a float (`specs.cmp_float`): the sign of `x·down e - (±m·up e)`, `-1` for a NaN or `+∞`, `1` for `-∞` | proved: `cmp_f64` | |
| `bigint.eq_f64` | `eq_f64` is `cmp_float = 0`, never for a NaN | proved: `eq_f64` | |
| `bigint.marks` | every function ends and never panics, but those that state an exemption with its reason (`#[partial]` for a printer or a test, `panics_only_if` for an abort by design); a caller's proof uses both | proved: `marks` | |
