# Log of `lanes`

## Forecast (write it before the work, and leave it)

Written at 11:43 UTC, before the translator or the engine had run on any of the 30: [set/FORECAST.md](set/FORECAST.md). Unchanged since. In short: 19 of 30 in blocks, 9 wins (6 to 11).

## Where it stands

- 26 of the 30 give Julia's bits at 7 sizes, bad inputs included, on the Mac and on x86, and on randomly changed inputs. QuickSort is refused by the rule for frames; LogisticSGD, ParseIntegers and Correlation aren't translated.
- Of the 12 sealed loops, 10 give Julia's bits. XoshiroFill is refused; on Utf8Length the translator crashes.
- **Five rounds on the Mac** (`results/TABLE.md`): at n = 4,096 the engine wins 4 of 30 and 0 of 12; at 65,536 it wins 6 of 30 and 1 of 12 (before the fixes 2 of 12: KMeansAssign is now at 1.046). **The kill test fires** (7.5 of 30 were needed).
- **The same graphs as PTX** (`gpu/`): the main nest of 16 of the 42 loops runs on the RTX 4090 with Julia's bits.
- The rule for frames is proved for the model (`frames/`), and runs as `writer` in `tr/graph.jl`; `results/rule.txt` has its verdict on every recursion that the 30 reach.
- The vector loop of six instructions is proved (`running/`).
- **13:35 UTC: the translator and the engine are frozen** at the commit "frozen". The 12 sealed loops are opened after it. A wrong answer may still be fixed, and is then listed under "What failed"; nothing is made faster any more.

- **14:05 to 15:30 UTC: a fresh reviewer broke the claim "never a wrong answer"**, after the freeze. 25 small loops were silently wrong and two crashed; of the 30, WelfordVar and Correlation differed on other inputs than mine. After those fixes, random loops found ten more faults. All are fixed (below), and all numbers were taken again after the last fix. The state from before is the commit "the 30 on the GPU".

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

9. **Fixes after the freeze are for right answers only.** Most make the translator stricter. Two make it exact again where a stricter rule had refused too much: which error a branch throws (it now reads the function that throws), and global arrays (now taken like an argument, with the check for shared memory). Nothing was done for speed.
10. **`@simd` sums of floats are refused.** Julia leaves their order to LLVM, so there are no "Julia's bits" to compare with. This takes Correlation out: 26 of 30, not 27.
11. **The sign and payload of a NaN aren't promised,** by Julia neither. The tests count such differences on their own.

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
| 26 of 30 loops give Julia's bits, errors included | ran | `results/check.txt`, `random/inputs.jl` |
| Frames on eight small recursions: Julia's bits, or giving up | ran | `results/check.mini3.txt` |
| 10 of the 12 sealed loops give Julia's bits, with the translator frozen before they were opened | ran | `results/check.sealed.txt` |
| 6 of 30 and 1 of 12 beat Julia at n = 65,536; 4 and 0 at 4,096. At 5,003 and 70,001 the ratios are the same within 0.08 | ran, five rounds on the Mac, twins within 3% for all of these | `results/TABLE.md`, `results/time.odd.txt` |
| 16 of 42 main nests on the GPU with Julia's bits | ran | `results/gpu.txt`, `results/gpu.sealed.txt` |
| Storing at once and taking back is cheaper than two passes for 12 of 13 loops, up to two times | ran on a busy machine: a hint | `results/gpu.time.txt` |
| A column instruction costs at least 0.116 ns a lane on the M2, most of it loads and stores | ran, once | `tr/opcost.jl` |

## What the reviewer broke, and the fix

My tests had one fixed input for each size. That hid most of this. The reviewer wrote random loops and changed the inputs.

| What was wrong | Fix |
|---|---|
| A result that is one of the loop's inputs was read from the wrong place (WelfordVar) | results are renumbered too |
| A block that had to start again kept its running sums from the first try, and stores that weren't written down | sums are put back; such a block writes down every store |
| Two stores and a load on one array: only one pair went in order | if one pair of an array goes in order, all of them do |
| A block that was cut short before the event lost its last lane | the cut is compared with the event's lane |
| Steps in order that may end the loop ran after sums and stores that count on the block's length | they run first, or the loop is refused |
| An inner loop ran for a lane that had already left or failed | an inner loop knows its place in the turn |
| A store before an error in an inner loop was dropped | stores are laid down before the error |
| The wrong type of error, where the code before the `throw` may fail itself | what may fail before it is looked at; if it isn't certain, give up |
| A variable that was never set gave a zero | it is an `UndefVarError` |
| Tables `(1, 2)` and `(1.0, 2.0)` were taken for one | compared by `===` |
| A global array was read as a constant | read when the loop starts, like an argument |
| `muladd` rounded once where LLVM rounds twice | a product that two operations need, up to its sign, is rounded alone |

**Found after that by random loops,** first the reviewer's, then longer runs, and a fourth generator of mine for recursions and math functions:

- A load could be written out after a store that comes later in its turn. Now every load's place is checked when it is written out, and a wrong place is a refusal.
- Loads in an inner loop didn't take part in the check for overlap, and packed lanes were counted too low in it.
- An inner loop that was written out turn by turn lost the condition for its first turn.
- An inner loop's stores ran before a step in order that could still end the loop.
- A running value that is another one's last value (`s1 = i`) was handed to the next block one block late.
- A number that the step to the next block needs was made only on the way out. My tests passed because an earlier call had left it in the register. Since then all tests start with rubbish in every register.
- A value that existed already wasn't copied into the array it should have been written to.
- A packed branch read a column that wasn't packed. Now a check of every program refuses this (`packs!` in `tr/encode.jl`). Another fault in the same place (two columns changed places inside a packed branch) was found by reading; the fix costs BlackScholes 3%.
- "This variable never changes" was concluded while assuming that two variables are equal, and kept after that assumption fell.
- A recursion that never calls itself, once its conditions are known, was taken for a loop without an end.

**Now** (`random/`, all on x86, all after the last fix):

| Test | Result |
|---|---|
| 57,698 new random loops, four generators | 53,842 the same bits, 403 differ only in a NaN, 159 give up, 3,292 refused (1,201 of them by an internal error), **2 differ: there Julia is wrong** (`random/julia_zero.jl`), and at `-O0` it agrees with the engine |
| The 350 random loops that had failed | none wrong |
| 37 of the 42 loops on randomly changed inputs (`random/inputs.jl`), 4.3 million runs; QuickSort only where it doesn't give up | none wrong |

Not counted as wrong: the bits of a NaN, also where `copysign` makes a number of its sign. One loop of 18,435 differed in the last digit: `tanh` of a constant, where LLVM rounds a `muladd` once and our rule twice. Julia leaves that open, and I left it.

**What this says, and what it doesn't.** Short random runs had been clean when a longer one still found a fault in about 3,000 loops. The translator and the engine are unproved, and I expect that a new kind of random loop would find more.

## Found in Julia

`f(x) = 0.0 * min(0.0 - x, 1.0)` gives `f(0.0) == -0.0` in 1.14.0-rc1, on x86 and on the M2; right is `0.0`, as in 1.12.6 and at `-O0`. LLVM 23.1.4 marks the call of `llvm.minimum` with `nsz` (the sign of zero doesn't matter), though the product with `0.0` still depends on it. Ready to paste in the report. I found no issue about it in Julia's, LLVM's or Verne's tracker with a few searches.

## What failed, and why

- **First timing: no loop of 25 beat Julia.** What helped, in this order: branches that run only on their lanes, programs for fixed conditions, inner loops written out, faster integer division, several sums side by side.
- **A recursion's stop was lost inside a block,** so three loops with errors ended as if nothing had happened. Found by `set/mini3.jl`, not by the 30.
- **A store on the way to an error was forgotten** (`r[1] = -7; throw(...)`). Found by reading. Now such a path gives up.
- **The first list of what writes was a list of what is forbidden,** and missed several builtins. Now it is a list of what is allowed.
- **`muladd` in rc1's `x^5` isn't fused** where another operation needs the same product. Our rule follows that, but it is a guess about LLVM, not a law.
- **An `OpaqueClosure` made from changed code crashes in rc1** if the caller knows its type. Called through an unknown type it works. Not made small yet.
- **The proof subagent planted faults** to test its own check. The night's rules forbid that. I removed the script and its claims; it stays in the branch's history.

## Next step

The report. After that, for whoever goes on: random loops first, speed second.
