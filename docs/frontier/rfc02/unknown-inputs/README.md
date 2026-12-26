# Theorems for all inputs

**When the program is known and its inputs aren't, the definition of Julia computes by itself until it needs an input.**
`flatten.ts` follows both sides of an unknown test. It writes a plain function on words and lists and proves that the machine computes it.

| Proved here | From Julia's code for | Written |
|---|---|---|
| `Branch.f_is`, `Loop.s_is` | a branch and a call, and a sum up to n | by hand |
| `Field.whole`, `Vector.total_is`, `ByHand.computes` | adding into a field, summing a vector, creating and updating a Ref | by hand |
| `S`, `F`, `Gcds`, `Pairs`, `Power` | five functions on words, including nested loops and calls | by `flatten.ts` |
| `Sref`, `Sfield`, `Add` | `sref`, `sfield`, `add!` on a caller's Sum | by `flatten.ts` |
| `Total`, `FillWith`, `AddTo`, `AtIndex` | `total`, `fill_with!`, `add_to!`, `at_index`, including throws | by `flatten.ts` |
| `LibraryFill` | Julia's `Base._fill!` from rc1 `base/array.jl` lines 373–378, specialized to a vector and a word | by `flatten.ts` |
| `Person`, `Caller`, `WordSums`, `Plus`, `Fills`, `Examples` | clients of the generated proofs, including the updated prefix when the source runs out | by hand |

Each generated file starts with `plain`. Fuel pays for visits to loop heads. `none` means too little fuel. For an object function,
`computed` takes `plain f … ≡ some z` to `Runs (Post …) z (calls …)`. Read `Post` to see the exact observation.
`Runs` supplies a finite number of quiet moves. A return passes the answer to `put_value`. A receiving statement can store it.
An empty frame discards it and stays unchanged. For `sref` the field and the word passed to `put_value` both hold the descending sum
modulo 2^64, zero for nonpositive inputs (`WordSums.whole`). A throw gives the stack above the caller, the exact
`BoundsError(vector, (index,))` and the next move that starts unwinding. The caller may have a handler. The proof stops there.

## What to supply

Give the function, output module, image and source name. There is no loop annotation or side file of move counts.
`input.ts` reads the method signature and specializes ordinary untyped number arguments to Int64.
The object description is a location, its contents and a lookup equation. At each loop head the script abstracts the contents,
keeps the locations, and carries the fact that every other lookup agrees with the original heap.

- For a mutable struct with one Int64 field, the contents are one word. For a local allocation, `Scan` finds the type, bytes and initial cell.
  `Objects.Extra` gives the exact insertion. It adds one entry if the maker's next name was free. `grown` accounts for the maker and room.
- For a vector the contents are a list. `Arrays.Has` describes the header and a separate Memory starting at offset zero, with arbitrary spare cells.
  `Tracks` preserves those cells and all other objects. `add_to!` returns the destination. Pass `same = true` with equal descriptors for aliasing.
  The second list is then ignored. Otherwise `Link` requires the source header and Memory to be distinct from the destination Memory.
  Lengths can differ. If the destination length plus one fits Int64, `Plus.whole` proves that a short source gives
  `bounds_b j xs` at the first missing index, with the written prefix in `xs`.
- `Scan` asks for the next relevant verb, return or jump. It abstracts names and values only while exploring.
  Each output proof runs the real definition, including dispatch, frame changes and allocation. `Paths.step` joins the moves.
  The script checks the result before keeping it. The checker need not trust the script.

**What the theorems don't say.** These are claims about the exported image. The exporter from Julia 1.14.0-rc1 is unproved.
One thread, no outside events, known argument types and the world at the end of the image. No claim about compiled code or nontermination.
The generated theorem alone does not pick enough fuel. `WordSums` does for the field loops. `WordSums.total`, `Plus` and `Fills` do for the vector loops
when length plus one fits a signed word. The script handles one local allocation before the loop or caller objects.
Writes target the first vector. The script does not infer multiple allocations, overlapping windows, arbitrary struct layouts or other exception classes.

## Reproduce

For an archive without Git metadata, set `RATTLE` to the Rattle checkout and `EVAL_WORK` to an existing scratch directory.
If the definition lacks a local project file, `antt.sh` mounts its sources in that directory.
`S`, `F`, `Gcds`, `Pairs` and `Power` are still in the form of the script's first version, which `../plain-rattle` reads; `flatten.ts` writes them in
another form today. `base/` has a copy of the first version that knows more about calls into Julia's library. The two are to become one.

Run in this folder. `antt.sh` writes the project file that the script needs. A new function goes at the end of `programs.jl`.
Add `tNNN()` probes to bring in the methods its paths call, including a failing probe for a throw. Keep the old function numbers stable.

```sh
./antt.sh check --no-cache src
bun flatten.ts gcds Gcds
bun flatten.ts sref Sref
bun flatten.ts sfield Sfield
bun flatten.ts 'add!' Add
bun flatten.ts total Total
bun flatten.ts 'fill_with!' FillWith
bun flatten.ts 'add_to!' AddTo
bun flatten.ts at_index AtIndex
bun flatten.ts '_fill!' LibraryFill --image ProgramsImage --source array.jl
bun show.ts FILE NAME
bun stuck.ts FILE NAME
"$JULIA" -O1 --startup-file=no --threads=1 ../definition/tools/export.jl --batch programs.jl src
```

For another image, put its exported module in `src`, name it in `src/Lib.antt`, and use e.g.
`bun flatten.ts countdown Countdown --image OtherImage --source other.jl`.
The source is the basename recorded by Julia, which may be a library file.
The defaults are `ProgramsImage` and `programs.jl`. For loops, use one method of that function in the image. The source selects the method text, and `Local.body_of_in` takes the first matching body by function type.
`Common.start_in` and the `Local` functions ending in `_in` take the image explicitly.
