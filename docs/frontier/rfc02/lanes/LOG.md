# Log of `lanes`

## Forecast (write it before the work, and leave it)

Written at 11:43 UTC, before the translator or the engine had run on any of the 30: [set/FORECAST.md](set/FORECAST.md). Unchanged since. In short: 19 of 30 in blocks, 9 wins (6 to 11).

## Where it stands

- 27 of the 30 give Julia's bits at 7 sizes, bad inputs included, on the Mac and on x86. QuickSort is refused by the rule for frames; LogisticSGD and ParseIntegers aren't translated.
- Of the 12 sealed loops, 10 give Julia's bits. XoshiroFill is refused; on Utf8Length the translator crashes.
- **Five rounds on the Mac** (`results/TABLE.md`): at n = 4,096 the engine wins 4 of 30 and 0 of 12; at 65,536 it wins 6 of 30 and 2 of 12. **The kill test fires** (7.5 of 30 were needed).
- **The same graphs as PTX** (`gpu/`): the main nest of 17 of the 42 loops runs on the RTX 4090 with Julia's bits.
- The rule for frames is proved for the model (`frames/`), and runs as `writer` in `tr/graph.jl`; `results/rule.txt` has its verdict on every recursion that the 30 reach.
- The vector loop of six instructions is proved (`running/`).
- **13:35 UTC: the translator and the engine are frozen** at the commit "frozen". The 12 sealed loops are opened after it. A wrong answer may still be fixed, and is then listed under "What failed"; nothing is made faster any more.

## Decisions, with reasons

1. **42 loops, not 30: 12 stay sealed** until the translator is frozen. I see the 30 before I write the translator, so they can shape it. The sealed ones can't, and they say how far it generalizes.
2. **The translator reads optimized typed code** (`code_typed`), not lowered code. Julia's inliner and its removal of small structs have run, so a call to `getindex` is a compare and a load. The brief allows "lowered (or inferred)".
   *Price:* Verne would need such an inliner over its resolved code. Calls that Julia left as calls (`exp`, `sin`, user functions) are inlined by the translator itself.
3. **The engine is new,** a general one. The old engine has one driver for each kernel shape (map, exit loop, branch, tree), so it can't run a program made by a translator. Kept: blocks of 512, columns, fused instructions, frames.
4. **Julia keeps the code around the loop nest** (allocating the result, the last `sqrt`). The nest is cut out of the typed code and a call to the engine is put in its place. Both sides are then timed by the same clock on the same arrays.

5. **Conditions that don't change in the loop** (is this step 1? is the exponent 3?) are looked at when the loop starts, and the program is made for them. Made once for each set of answers, then kept.
6. **A recursion whose calls of itself all come last is a loop.** Otherwise its calls go into frames, if the rule allows it. A frame that can't go on (deeper than 400, or errors of two sorts) stops the block; the block takes its stores back, tries half as many lanes, and gives up at one.
7. **Giving up is a result of its own,** never counted as a translated loop. `tr/check.jl` prints it as `GIVES UP`.

8. **Arrays that share memory, or don't start where their memory does, are refused at the call** (a few compares). Julia's in-place `f(a, a)` therefore gives up.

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

| What | How sure | Where |
|---|---|---|
| Frames equal Julia's order if nothing that the calls reach writes, with a fallback | proved, for a model | `frames/`, `frames/run.sh` |
| One vector loop makes its lanes' moves at once: six instructions, 15 to 21 lines for each further one, 243 shared | proved, for a copy of the loop with other casts | `running/`, `running/run.sh` |
| 27 of 30 loops give Julia's bits, errors included | ran | `results/check.txt` |
| Frames on eight small recursions: Julia's bits, or giving up | ran | `results/check.mini3.txt` |
| 10 of the 12 sealed loops give Julia's bits, with the translator frozen before they were opened | ran | `results/check.sealed.txt` |
| 6 of 30 and 2 of 12 beat Julia at n = 65,536; 4 and 0 at 4,096 | ran, five rounds on the Mac, twins within 3% for all of these | `results/TABLE.md` |
| 17 of 42 main nests on the GPU with Julia's bits | ran | `results/gpu.txt`, `results/gpu.sealed.txt` |
| Storing at once and taking back is cheaper than two passes for 12 of 13 loops, up to two times | ran on a busy machine: a hint | `results/gpu.time.txt` |
| A column instruction costs at least 0.116 ns a lane on the M2, most of it loads and stores | ran, once | `tr/opcost.jl` |

## What failed, and why

- **First timing: no loop of 25 beat Julia.** What helped, in this order: branches that run only on their lanes, programs for fixed conditions, inner loops written out, faster integer division, several sums side by side.
- **A recursion's stop was lost inside a block,** so three loops with errors ended as if nothing had happened. Found by `set/mini3.jl`, not by the 30.
- **A store on the way to an error was forgotten** (`r[1] = -7; throw(...)`). Found by reading. Now such a path gives up.
- **The first list of what writes was a list of what is forbidden,** and missed several builtins. Now it is a list of what is allowed.
- **`muladd` in rc1's `x^5` isn't fused** where the same product is also computed alone. Our rule follows that, but it is a guess about LLVM, not a law.
- **An `OpaqueClosure` made from changed code crashes in rc1** if the caller knows its type. Called through an unknown type it works. Not made small yet.
- **The proof subagent planted faults** to test its own check. The night's rules forbid that. I removed the script and its claims; it stays in the branch's history.

## Next step

The red team's findings, then the report.
