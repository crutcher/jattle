# Review of the ten claims, before any proof

*It read the kernel of commit `d5b7b97f`. Its faults at width 0 are repaired since then, so two of the 22 declarations in `Review.antt`, which showed them, no longer check.*

No false claim found. Nine are exact; `lcm` rests on a definition whose name nobody has justified. Every `Throws` says only the type of the exception.

## How it was tested
- `jl/claims.jl`: each claim transcribed over BigInt, against rc1, with edge values and at least 100,000 random inputs each. Disagreements: 0. Inputs: mod, fld, gcd, lcm 652,049 each; ispow2 100,743; invmod 102,743; ndigits 100,743; isqrt 120,743 (100,000 at a square or next to one); power 137,548; binomial 273,321 (166,177 returned a number, 1,092 lie at the border where the number stops fitting).
- `jl/control.jl`: the same with every result off by one and every error renamed. It disagrees on every input, so the comparison can fail.
- `jl/cover.jl`: the exporter's front half, then some 411,000 more runs of the Julia-side kernel on random inputs. No method, fact, tuple type or field was reached that the image lacks. For the hard functions that is only 700 to 2,000 runs each, so it is evidence and no proof.
- `src/Closed.antt`: 150 closed runs of the AnTT kernel on fresh random inputs agree with rc1 (for errors, the type only).
- `src/Review.antt`: `one_value` and `not_both` proved; the claims' terms evaluated at numbers, to check how they parse; the wrong primitives shown by `refl`.

## Claim by claim
All are for `Int64` arguments only, by the positional method.
| Claim | Promises | Doesn't promise |
|---|---|---|
| mod | for y ≠ 0 the one r with x = q·y + r, between 0 and y and not y; by 0 a DivideError. (smallest, -1) gives 0 | - |
| ispow2 | true exactly if x is 2^k as a signed number; the smallest number gives false | nothing missing |
| invmod | for odd n the one inverse modulo 2^64; for even n (0 too) a DomainError | the two-argument `invmod(n, m)` |
| ndigits | the one count of decimal digits of the absolute value, 1 for 0, 19 for the smallest number | other `base` and `pad`: only the call without keywords |
| gcd | the gcd of the absolute values; OverflowError exactly if it is 2^63 (both in {0, smallest}, not both 0) | - |
| fld | the one floor quotient; DivideError for y = 0 and for (smallest, -1) | - |
| lcm | a·b/gcd of the absolute values, 0 if one is 0; OverflowError exactly from 2^63 on | that this number is the least common multiple: `least_multiple` is only a formula |
| isqrt | the one floor root; DomainError below 0. `r < W` isn't written but follows from r·r ≤ x | that DomainError holds x: it holds a Float64 made from x |
| power | x^p modulo 2^64 for p ≥ 0, 0^0 = 1; for p < 0 the right answer for 1 and -1, else DomainError | no overflow error, as in Julia; `mul` other than `*` |
| binomial | 0 for k < 0; the number if it fits; OverflowError exactly if it doesn't | - |

The cases of each claim cover every input: each split is decidable, and binomial's third part is the exact negation of the second one's premise. Every result is pinned to one value, since `as_int` is one-to-one below 2^64.

**For binomial's prover.** With n < 0 and k odd the code throws at 2^63, although -2^63 fits. The claim is true only because C(N, k) is never 2^63 for 2 ≤ k ≤ N-2 and N < 2^63: a power of 2 that divides C(N, k) is at most N (Kummer). That lemma is needed. N = 2^63 comes from n = -2, which the code handles by itself.

## Proposed changes
1. `lcm`: prove beside the claim `(a b : ℕ) → 0 < a → 0 < b → (0 < L) × (a ∣ L) × (b ∣ L) × ((m : ℕ) → a ∣ m → b ∣ m → L ∣ m)` with `L = least_multiple a b`. `gcd` has its law in the library already.
2. `Throws`: add `Raises vs v = (fs : List Frame) → (k : ℕ) × (at k (calling vs fs) ≡ raised v)`. Use `obj 17 empty` for mod and fld. For invmod and power say that the first field is the argument: `(rest : Vals) × Raises … (obj 18 (more (i64 n) rest))`, and `i64 p` for power. Or say "the type only" in the claims' comments.
3. `ndigits`: say "in base 10, without keywords" in the comment.

## Returns and Throws
`Returns` is meaningful: with no frame below, the run ends in `done v`, which stays. So one call has at most one value (`one_value`), and can't both return and throw (`not_both`). `stuck` is neither, so a missing method or fact makes a claim unprovable and never wrongly true.

## Where a primitive answers and Julia differs
None of these is reached by the ten functions on any input that was run.
- `trunc_int` to a type that isn't in `width`'s list (Bool, Char): `trunc_int(Bool, 3)` gives `int 1 0`, rc1 gives `true`. Fix: `fails_if (eqb (width t) 0)`.
- `fptosi` to such a type gives `int t 0` for |x| < 1. Same fix.
- `egal` says that `obj 2 empty` (a `Nothing()` made by `new`) isn't `nothing`; and it calls two objects without fields alike even if their type is mutable.
- `new` and `new_of` don't check the fields' types or number; Julia throws a TypeError.
- `code_of` drops an integer's type: `1` and `0x01` are one question to `apply_type`. No such question is in the tables.
- `nearest` has no infinity. Nothing here gets that large.

## Trusted
- **The exporter.** A form that it doesn't know (a C call, `isdefined`) becomes the value `strange`, and an `EnterNode` a plain value: the run goes on instead of getting stuck. The image has none of these (forms counted by `cover.jl`), but it should be an `error(…)`.
- The tables: which method a call runs, types' answers, tuple types, field places. They are rc1's answers in one world: a later method or a redefinition isn't covered.
- That `step` and `do_prim` are Julia's meaning of lowered code. The compiler, its optimisations and the annotations such as `@assume_effects` are outside.
- `Base.powers_of_ten` is a mutable `Vector`, read as a constant: `ndigits` is right only while nobody writes to it. It is the only mutable global in the image, and all globals are `const`.
- `sqrt_llvm` rounds correctly (IEEE), and the floating-point mode is the default one.
- No stack overflow, no lack of memory, no interrupt. `@inbounds` is ignored and bounds are always checked.
- AnTT itself with its native numbers, and its library's `gcd` and `ℤ`.
