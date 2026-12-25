# pow08: Julia 1.14.0-rc1's `x^n` for Float64, proved equal to a transcription of its source

A spike for RFC 08's follow-up (item 4). It tests the RFC's claim that a math function can be copied
from the pinned `base/special/*.jl`, with the fusion map, and proved equal to a transcription over
RattleIeee: `specs/Lib.antt` transcribes `^(::Float64, ::Integer)` and `pow_body`
(`base/special/pow.jl:58-70`, `:126-152` at tag `v1.14.0-rc1`), and `pow` in `src/lib.rt` is proved
to compute it, bit for bit, NaN payloads included.

**Use it when:** you need an example of Julia library code moved into Rattle with its fused and unfused
roundings pinned by a spec, or a template for the next math function (`exp` is mapped in
`../fusion-map.md`).

**Not for:** `x^n` outside `-2^12 <= n <= 3 * 2^13`, where Julia calls `pow_large_int`: `pow` gives
`None` there. Nor `Float32` or `Float16`.

## What it proves

- `specs/Lib.antt` states `pow x n`, with `n` as verne holds an `Int64` (its word). The arithmetic is
  verne's `Float64` layer (`crates/verne/base/specs/Float64.antt`); `ffma` adds `fma` as RattleIeee's
  `mul_add binary64` with the layer's NaN rule on three operands (the first NaN operand, quieted; an
  invalid operation gives the default NaN). `two_mul` takes its `have_fma` branch. The loop is
  `loop`, recursion on a fuel bound, and `pow_body` gives it fuel `n`.
- The fusion map's sites: the `muladd`s for `err` (`pow.jl:140`, `:149`) are `ffma`; the final one
  (`:151`) is `fmul` then `fadd`.
- `proofs/Lib.antt`: `loop-fuel` (any fuel of at least `n` gives the same result), `loop-step` and
  `loop-exit` (the code's loop keeps "fuel `n` for `n`"), and the answer to the loop's one goal.
- `ffma` in `src/lib.rt` is `f64::mul_add`, whose contract (`forget_nan_bits result ≡ mul_add …`)
  the default tactic connects to the spec with `canon-nan`.

## How it is checked

`bazel build //docs/frontier/reviews/08/pow:pow08` proves it. `../plants-pow.json` lists 20 bugs
planted to see the build refuse each claim, for `tools/python/plant.py`: the NaN layer, each `muladd`
site and `two_mul`'s `fma`, the special cases (`n` = 0, 1, 2, 3, -2), `inv`'s low part, the final
`iszero` test, the loop's test and parity, and the range's two ends.

`bazel test //docs/frontier/reviews/08/pow:pow08_test` checks 44 inputs against rc1's bits
(`src/tests.rt`), and the range's ends. [run/](run/) runs `pow` on a whole input file: on the 10^6 of
`../pow_model.py gen 1000000 793`, its output is byte for byte rc1's (`../out/pow_spike.txt`).

## Pitfalls

- `loop`'s fuel is `n` itself, not a fixed count: a fixed count (16 is enough for `n < 2^15`) would
  need a lemma that it suffices, and `loop-fuel` makes that unnecessary.
- The two sites for `err` are "either" in the fusion map: rc1's 10^6 results don't move when they are
  unfused. The spec pins them fused, as rc1's code is; the proof, not the sample, catches a change there.
- NaN payloads are class Any (RFC 08 §1): `ffma`'s rule is one choice that matches rc1 on every input
  tried, not a promise about `vfmadd`'s operand order.
