# When may a frame hold two calls of one activation?

*Draft of 2026-12-25, before the proof. The proof's own statements win over this page.*

A **frame** holds a block of activations of one function, all at the same place in the code. Calls that *different* activations make at that place always go into one new frame together: lanes are separate machines.
The question is about **two calls of the same activation**, such as `fib(n-1) + fib(n-2)`. Julia finishes the first before it starts the second. A frame that holds both starts them together.

## The rule, on lowered code

Let `c1` and `c2` be calls in one body, `c1` before `c2` on every path to `c2`. They may share a frame if

1. **Asked before told.** Neither the arguments of `c2`, nor any branch that decides whether `c2` is reached, needs the result of `c1`, through registers or through memory.
2. **Nobody writes.** Neither callee (with all that it calls), nor the code between `c1` and `c2`, writes anything that can be read from outside its own activation: no store, no output, no random number, no task.
   Reading is allowed.
3. **What lies between can wait or can't fail.** Code between the calls runs after both if it needs `c1`'s result, and before both if it doesn't; code that moves before `c1` may throw only if the frame then falls back (4).
4. **A failure falls back.** If any activation of the frame throws, or a budget of moves runs out, the frame's answers are dropped and the elements run again in Julia's order.
   The budget matters: if `c1` throws, Julia never starts `c2`, and `c2` alone might never end.

1 to 3 are read off the code once. 4 is the engine's.

## Its relation to *Order*

Take the body and turn each call into `spawn`, and each first use of a result into `fetch`. Point 1 says that this can be done with both spawns before the first fetch. Point 2 says that the forked program has no race.
Julia's own order is one order of the forked program: depth first. So *Order* gives the same end for every other one, and a frame is one of these.
Point 2 is only the part that code alone can show. The exact condition is "no race", and `Owned` can check that while it runs: two halves of a sort write separate ranges.
