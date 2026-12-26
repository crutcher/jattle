# Theorems for all inputs

**When the program is known and its inputs aren't, the definition of Julia computes by itself until only the program's own arithmetic is left.** Dispatch, frames, nested calls and
the heap compute away. So a theorem about a Julia function for *all* inputs costs what the function's own mathematics costs, and little more.

| Proved here | From Julia's code for | Written |
|---|---|---|
| `Branch.f_is` | `f(x) = x > 0 ? x + 1 : g(x)` | by hand |
| `Loop.s_is` | `while n > 0; r += n; n -= 1; end`, for every `Int64`: n(n+1)/2 as a word | by hand |
| `Field.whole` | the same, adding into a field of an object, in any heap, for any caller | by hand |
| `Vector.total_is` | the sum of a `Vector{Int}` of any length, in any heap, for any caller | by hand |
| `S`, `F`, `Gcds`, `Pairs`, `Power` | five functions on whole numbers, two of them with nested tests or loops | **by `flatten.ts`** |
| `Person.antt`, `Caller.antt` | what a person adds to `S`, and a caller that uses the callee's theorem | by hand |

`flatten.ts` reads the lowered code, asks the checker what each move does, goes both ways at an unknown test, and writes a *plain function* with the proof that the machine computes it:
`computed : plain fuel arguments ≡ some v → Back w g v (calls w g …)`. **It stops** at the first allocation, at a read of an unknown object, and at a test that may throw.

**What the theorems don't say.** They are about the image `src/ProgramsImage.antt`, which an unproved exporter made from Julia 1.14.0-rc1. One thread, no outside events, known types of
the arguments. Nothing about Julia's compiled code, and nothing about a call that never ends.

```sh
./antt.sh check --no-cache src            # all of it from nothing, 2.2 s and 290 MB, with the definition's modules
bun flatten.ts gcds Gcds                  # writes src/Gcds.antt from programs.jl's `gcds`
bun show.ts FILE NAME; bun stuck.ts FILE NAME     # where does a term's computing halt?
$JULIA -O1 --startup-file=no --threads=1,0 ../definition/tools/export.jl --batch programs.jl src      # the image, after a change of programs.jl
```

A new function goes into `programs.jl`, with a `tNNN()` that calls it so that the exporter takes its methods along. The proofs name no event of the image, so they survive that.
