# Log of `lanes`

## Forecast (write it before the work, and leave it)

*Follows once the set of 30 is frozen, and before the translator has run on any of them.*

## Where it stands

- 11:35 UTC: a subagent collects 42 loops without knowing the engine; a fixed draw splits them into the 30 (`set/`) and 12 sealed ones. A second one proves the rule for frames (`frames/`).
- Julia rc1 for macOS is unpacked on the Mac in `~/verne-lanes/jl` (same commit as here).

## Decisions, with reasons

1. **42 loops, not 30: 12 stay sealed** until the translator is frozen. I see the 30 before I write the translator, so they can shape it. The sealed ones can't, and they say how far it generalizes.
2. **The translator reads optimized typed code** (`code_typed`), not lowered code. Julia's inliner and its removal of small structs have run, so a call to `getindex` is a compare and a load. The brief allows "lowered (or inferred)".
   *Price:* Verne would need such an inliner over its resolved code. Calls that Julia left as calls (`exp`, `sin`, user functions) are inlined by the translator itself.
3. **The engine is new,** a general one. The old engine has one driver for each kernel shape (map, exit loop, branch, tree), so it can't run a program made by a translator. Kept: blocks of 512, columns, fused instructions, frames.
4. **Julia keeps the code around the loop nest** (allocating the result, the last `sqrt`). The nest is cut out of the typed code and a call to the engine is put in its place. Both sides are then timed by the same clock on the same arrays.

## The design, in ten lines

- A body without inner loops is turned into one list of pure operations, with conditions in place of branches. Each iteration is a lane. What fails, leaves or stores is an *event* with a condition and a place in the order.
- Stores wait until the block's end. The first event in Julia's order (lane, then place) cuts the block: lanes before it count, its own lane counts up to it, later ones never happened. This is *Guess* with commit in order.
- Values are **uniform** (one number for the block), **affine** (`base + lane * step`: counters and most indices) or **columns**. Tests on affine values cost a few scalar operations a block; that covers most bounds checks.
- What a turn needs from the turn before (a cycle in the graph) runs lane by lane inside the block, and gives columns for the rest. So `s += f(x[i])` computes `f` in blocks and adds in order.
- Inner loops with the same number of turns for all lanes keep their counters uniform. Others have a mask of live lanes and pack them when few are left. A costly branch packs its lanes.
- An array that is written and read in the block is checked by its ranges at run time. A conflict shortens the block, down to one lane, which is always right.
- Which loop of a nest becomes the lanes: the cheapest by one cost rule. The loops around it are uniform.
- A path that the translator can't take (`UInt128`, a fast-math operation) becomes "give up here", and matters only if a lane gets there.

## What is proved or measured, and where

## What failed, and why

## Next step

The front end of the translator (`tr/`), tested on the 16 old kernels, which aren't in the set.
