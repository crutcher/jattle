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

11:55 UTC. **Seven of ten are proved** and rechecked here from nothing. `binomial` and `power_by_squaring` (Opus) and `isqrt` (Sonnet) are at work with the second kit. The lead is building a heap for `reverse!` in a scratch copy (`w/mem`).

| Function | By | Lines | of them machine | Minutes | Checker runs | Kit |
|---|---|---|---|---|---|---|
| `ispow2` | Sonnet | 128 | 22 | 2 | 18 | first |
| `invmod` | Sonnet | 156 | 36 | 3 | 30 | first |
| `mod` | Opus | 224 | 42 | 3 | 15 | first |
| `ndigits` | Opus | 242 | 70 | 6 | 22 | first |
| `gcd` | Opus | 593 | 154, and 183 to join | 8 | 15 to 27 | first |
| `fld` | Sonnet | 314 | 26 | 4 | 7, and 13 looks | second |
| `lcm` | Opus | 301, 21 of them for the name | 44, and 102 to join | 5 | 9, and 17 looks | second |

What repeated in the five reports, most named first: where to stop the machine and how many steps (all five); a tracer (four wrote or wanted one); lemmas about signs and words; `ifelse` on two words, which stops a run (`gcd`, `mod`). The second kit answers each: `look.sh`, `trace.jl`, exported lemmas, `Fast.antt`. `_gcd`'s loop, done again with it, takes 75 lines (`ExampleLoop.antt`).

## Decisions, with reasons

- **The brief's facts, checked.** 28 methods, 128 lines, `n < 2^63`: right. But the old kernel knows only `Int64`, has 13 primitives, no way to throw, no varargs, and a tuple type without its elements. All ten functions need more than that, so the kernel is rewritten and not only widened.
- **No timing here,** so the quiet machine matters only until about 12:00 UTC: until then short probes and small AnTT files.

- **One image for all ten functions,** so that `lcm` can use `gcd`'s theorem. 164 method bodies, 203 call signatures, 1,810 statements, 50 primitives. Exporting twice gives the same file. From now on the image is frozen: a new export could renumber the types, and proofs name them.
- **A method that no sample reached is missing from the image,** and the kernel gets stuck there. That can make a proof fail. It can't make a false one pass.
- **`Returns` speaks of a call with any frames waiting below,** and not only of a whole run: the same theorem then serves a caller. With no frames it is the whole run (`returns_top`).
- **What an exception holds isn't claimed,** only its type.
- **Doubles are whole numbers of 2^-1074.** Every finite double is one, in one way, so `sqrt` and rounding are defined on numbers. Infinities and NaN have no value: the kernel gets stuck.
- **Statements were frozen before any proof** (commit `d5b7b97f`); a change after the review is logged here.
- **Provers work in copies** (`antt/new.sh`), one fresh agent for each function, all with one brief (`BRIEF.md`).

- **After the first five, two repairs to the kernel** that the review asks for: `trunc_int` and `fptosi` to a type without a width must fail (no run reaches this). Not before, so that the first five all have the same kernel.
- **`lcm`'s claim is a formula,** a·b/gcd. Beside the proof there will be a theorem that this is the least common multiple.

## What is proved or measured, and where

- *Proved:* `Ispow2`, `Invmod`, `Gcd`, `Mod`, `Ndigits`. *Proved, by the lead:* `Local.antt` (a run never looks below its own frames), `Forget.antt` (wiping values out can't change how a run ends), `Logic.antt` (rules for calls and loops).
- *Ran, by the reviewer:* each claim, transcribed over `BigInt`, against rc1 on edge values and 100,000 or more random inputs: no difference.

- *Ran:* 12,989 answers of primitives (`Int64`, `UInt64`, `Int128`, `Int8`, `Float64`, on edge values) and 378 whole runs of the ten functions, computed by the checker and equal to rc1's: `export/run.sh`, then `antt/edges.sh`, 10 s. For runs that throw, only the exception's type is compared. The 17 primitives on types, structs and memory have no edge test of their own; only the runs use them.

## What failed, and why

- **The kernel's first try got stuck in 190 of 378 runs,** for two reasons: `getfield` on a type (`T.flags`), and the type of `Union{}`, which rc1 calls `Core.TypeofBottom`. Both are fixed. No primitive differed.
- **A path of this machine was published:** `antt-project.json` in commit `53f1cff9` names the folder of AnTT's library. `run.sh` writes that file now, and git ignores it. The commit stays in the pushed history, since nothing is force-pushed: a line for the report.

## Next step

Take the second five in as they come. Then: a function with memory, a licensed fast path, the red team, the report.
