# The claim

**Twelve functions of Julia 1.14.0-rc1's `Base` do what is written in the statements below, for every argument that they name:** on `Int64`s `mod`, `ispow2`, `invmod`, `ndigits`, `gcd`, `fld`, `lcm`, `isqrt`, `Base.power_by_squaring`, `binomial`, and on a `Vector{Int64}` `reverse!`, and `searchsortedfirst` for a vector in increasing order. (The words in the statements are ours; `power_by_squaring` has no documentation of its own.) Each theorem speaks of a run of the code that rc1 itself lowers, step by step, on the kernel in `antt/src/Kernel.antt` (with `Heap.antt` for the last two): what it returns, and for which arguments it throws an error of which type.

| Where | What |
|---|---|
| `antt/src/Statements.antt`, `MemStatements.antt` | the statements, in words and in AnTT |
| `antt/src/Image.antt`, `MemImage.antt` | the lowered code, written by `export/run.sh` |
| `antt/src/{Mod,Ispow2,…,ReverseMem,SearchMem}.antt` | the proofs |
| `fast/` | a Rattle `gcd` whose contract is stated with a run of `Base`'s own |

Check everything from nothing: `antt/run.sh check --no-cache src` (4 s). Compare the kernel with rc1: `export/run.sh`, then `antt/edges.sh`. Compare the Rattle function with rc1: `fast/compare.sh`.

**What is trusted:** AnTT with its native numbers; the exporter and its tables of methods and types, taken from one world of a fresh session; that `step` and the 52 primitives of `Kernel.antt` are Julia's. What an exception holds isn't claimed, only its type. That Julia's compiler, or a processor, keeps the meaning of the lowered code isn't claimed either.
