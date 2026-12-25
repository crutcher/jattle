# Log of `prove-base`

## Forecast (written 2026-12-25 11:27 UTC, before any proof; left as it is)

- **Proved:** 6 of 10. Sure: `mod`, `fld`, `invmod`. Likely: `ispow2`, `ndigits`, `lcm` once `gcd` is there. Even odds: `power_by_squaring`, `gcd`. Unlikely in an hour: `isqrt`, `binomial`.
- **Size:** median 200 lines; `gcd` and `binomial` over 400. **Minutes:** median 40.
- **The likeliest failure** isn't the mathematics but the machine under it: states that grow with every turn (stale values), a `refl` over a long symbolic run that meets the step limit, and 250 methods in one table.
- **The tool that pays most** will be a rule for calls (a callee's theorem used under any caller) or something that makes the state at a loop's head without writing it by hand.
- **Base is wrong somewhere in the ten:** 5%.

## The ten, frozen before the first try

`Int64` arguments throughout. First half, then second half, each easy to hard.

| | Function | Where | Why it is here |
|---|---|---|---|
| 1 | `mod(x, y)` | `int.jl` | easy: no branch, all in masks |
| 2 | `ispow2(x)` | `intfuncs.jl` | easy code, a fact about counting bits |
| 3 | `invmod(n)` | `intfuncs.jl` | a loop over a range, algebra modulo 2^64 |
| 4 | `ndigits(x)` | `intfuncs.jl` | leading zeros, a guess, a table in memory |
| 5 | `gcd(a, b)` | `intfuncs.jl` | hard: Stein's loop with shifts, one overflow error |
| 6 | `fld(x, y)` | `div.jl` | easy: masks, one error |
| 7 | `lcm(a, b)` | `intfuncs.jl` | a call of a proved function, and an exact claim about overflow |
| 8 | `isqrt(x)` | `intfuncs.jl` | a guess by floating point, then one Newton step |
| 9 | `power_by_squaring(x, p)` | `intfuncs.jl` | hard: loops in a loop, negative powers |
| 10 | `binomial(n, k)` | `intfuncs.jl` | hard: 128-bit products, and an exact claim about overflow |

The second half is somewhat harder than the first, so a gain there is not flattered by the choice. It is still two different sets of five: the comparison is a hint and no experiment.

## Where it stands

Choosing done; the kernel comes next.

## Decisions, with reasons

- **The brief's facts, checked.** 28 methods, 128 lines, `n < 2^63`: right. But the old kernel knows only `Int64`, has 13 primitives, no way to throw, no varargs, and a tuple type without its elements. All ten functions need more than that, so the kernel is rewritten and not only widened.
- **No timing here,** so the quiet machine matters only until about 12:00 UTC: until then short probes and small AnTT files.

## What is proved or measured, and where

## What failed, and why

## Next step

Exporter and kernel for one image that holds all ten.
