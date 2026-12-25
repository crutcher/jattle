# Fusion map: which `muladd` sites rc1 fuses (RFC 08 §2, follow-up item 3)

*Follow-up experiment, 2026-12-23, on the review's machine (Ryzen 9 5950X: AVX2 and FMA), against
Julia 1.14.0-rc1 (juliaup), source at tag `v1.14.0-rc1`. Not a decision.*

`muladd` on IEEE floats is `muladd_float`, a multiply and an add that LLVM may contract
(`base/float.jl:492`, `base/math.jl:1266-1284`). So "fused or not" belongs to each call site of each
compiled method. This map records rc1's choice per site, with the evidence: an exact model of the
function from the intrinsic set, each site switchable, searched over every combination against rc1's
own results on 10^6 inputs.

**Columns.** *Site*: the letter the model uses. *Source*: the call, at `v1.14.0-rc1`. *rc1*: the choice
that matches rc1: `fma` (one rounding), `*` then `+` (two roundings), or *either* (no input of the 10^6
moved, so the choice is free and copied code may take the cheaper one). *Mismatches*: of the 10^6, with
that site flipped and every other site at rc1's choice. A *home*: the map lives beside the transcribed
code that uses it, one file per function, and is rerun at every version bump, since a new LLVM, or the
function inlined into a new caller, can flip a site.

## `^(::Float64, ::Integer)`: `pow_body` (`base/special/pow.jl:126-152`)

Model: `pow_model.py` (the review's), inputs `pow_model.py gen 1000000 793`, rc1's results from
`pow_julia.jl`. `two_mul` takes its `have_fma` branch (`base/floatfuncs.jl:376-380`) and its
`fma_float` is always fused; the sites below are the three `muladd`s.

| Site | Source | rc1 | Mismatches with the site flipped |
|---|---|---|---|
| L | `err = muladd(y, xnlo, x*ynlo)`, in the loop (`:140`) | either | 0, unfused (`--sites E`) |
| E | `err = muladd(y, xnlo, x*ynlo)`, after the loop (`:149`) | either | 0, unfused (`--sites L`) |
| F | `muladd(x, y, err)`, the final one (`:151`) | `*` then `+` | 128,078, fused (the review's run) |

With L and E fused and F unfused (`--sites LE`), the model gives rc1's bits on all 10^6 inputs, and so
it does with either of L and E unfused as well (`out/pow_sites.txt`). F is
unfused because the other arm of its `ifelse` computes `x*y`: LLVM keeps one product for both, and
the shared product loses `contract` (the review, `out/pow_check.txt`). The final `muladd` is thus not an
optimiser's free choice in practice: it follows from how the source is written.

**Under #917's fix** (being tested on `verne/1.14-patches`, 2026-12-23) `:151` is an `fma` in the source, so F is
fused. The patched build that has it, 1.14.0-rc1.12, gives the model with `--sites LEF` on all 10^6 inputs, and
differs from rc1 on the 128,078 above (`out/catchup.txt`). So does rc1 with the method evaluated in
(`probes/pow917.jl`). A reference with that fix flips this one row.

## `exp(::Float64)`: `exp_impl(x, Val(:ℯ))` (`base/special/exp.jl:207-231`)

Model: `exp_model.py`, the intrinsic set of `pow_model.py`, rc1's 256-entry `J_TABLE` dumped by
`exp_julia.jl table` (`out/exp_table.txt`). Inputs `exp_model.py gen 1000000 793`: the whole range,
overflow and underflow, small magnitudes, the subnormal branch (`k <= -53`), 10^5 inputs where
`x*LogBo256INV` is within three ulps of a half-integer, random bit patterns (NaNs, infinities), and
special values. All 128 choices of the seven sites were tried (`out/exp_search.txt`).

| Site | Source | rc1 | Mismatches with the site flipped |
|---|---|---|---|
| N | `N_float = muladd(x, LogBo256INV, MAGIC_ROUND_CONST)` (`:209`) | `fma` | 239, unfused |
| U | `r = muladd(N_float, LogBo256U, x)` (`:212`) | either | 0 |
| L | `r = muladd(N_float, LogBo256L, r)` (`:213`) | either | 0 |
| 2 | `muladd(r, c3, c2)`, the innermost Horner step of `expm1b_kernel` (`:78-79`, `evalpoly`, `base/math.jl:75-86`) | either | 0 |
| 1 | `muladd(r, ., c1)` (`:78-79`) | either | 0 |
| 0 | `muladd(r, ., c0)`, the outermost (`:78-79`) | either | 0 |
| S | `small_part = muladd(jU, kern, jL) + jU` (`:216`) | `fma` | 110, unfused |

Every site fused gives rc1's bits on all 10^6 inputs, NaNs, infinities, subnormals and overflow
included. The search's ten best choices all give 0, and every one fuses N and S; from all fused,
unfusing any one of U, L, 2, 1 and 0 moves nothing. With every site unfused the model misses 349, and
against `-C x86-64`'s results on the same inputs it misses none (`out/exp_search_x86-64.txt`). That
agrees with the review's count of seven `vfmadd`s in `exp`'s native code: rc1 fuses all seven sites,
and only two of them change a result that the 10^6 inputs reach. The form `exp_impl(x, xlo, base)` (`:233`) belongs to `pow_large_int` and is
not mapped.

## Reading the map

- **Neither function needs more than a per-site choice.** No compiler change beyond fusing or not was
  needed to reproduce either function bit for bit, so §2's claim that a fusion map is enough holds for
  these two.
- **The choices differ in kind.** `exp` fuses everything; `pow_body` fuses everything but the one site
  whose product is shared with an `ifelse` arm. A rule "fuse every `muladd`" is right for `exp` and wrong
  for `x^n`; "fuse none" is wrong for both. Hence a map, not a rule.
- **"Either" is a measurement, not a proof.** A site marked *either* moved no result of 10^6 seeded
  inputs. It may move one elsewhere. For `exp` rc1's own choice is known, `fma` at every site (its
  native code has seven `vfmadd`s), and copied code takes it. For `pow_body`'s L and E the map says only
  that the sample can't tell; the spike (`pow/`) takes `fma`, and its proof, not the sample, pins it.
