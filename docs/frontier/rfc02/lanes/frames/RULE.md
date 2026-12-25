# When may a frame hold two calls of one activation?

A **frame** holds a block of activations of one function. When one activation calls twice, as in `fib(n-1) + fib(n-2)`, Julia finishes the first call before it starts the second. A frame that holds both starts them together.

## The rule, on lowered code

**A block of calls may share a frame if no code that the block can reach writes.** Reading, failing and running for ever are all allowed.
*Writes* means a store that can be seen from outside the activation, output, a random number, a task. "Can reach" covers the whole body and all that it calls: also what comes *before* the first call, and also when each activation calls only once.

Which frame a call goes into is then read off the code (`together` in `src/Code.antt`):

- A call joins the calls that are already out if neither its arguments nor a branch on the way to it needs one of their answers.
- If it needs one, it waits for the next frame. Ackermann's `A(m-1, A(m, n-1))` takes two frames, one after the other, and stays right.
- An operation between the calls is done at once if it needs no answer that is still out, and nothing that was put off reads or writes its register. Otherwise it waits. Waiting is always right.

**And the engine must be able to fall back:** if an activation fails, or a budget of moves runs out, the frame's answers are dropped and the elements run again in Julia's order.
The budget matters: if the first call throws, Julia never starts the second, and the second alone might never end.

## What is proved

For a model of lowered code (pure operations that may fail, loads, stores, branches, calls to itself), in AnTT, without holes or axioms: `src/Theorems.antt`, statements in `NOTES.md`.

- **Frames, with the fallback, equal Julia's order:** same answers, same first error, same memory, and it ends when Julia's order ends. For every block size, every budget, and three layouts of the calls.
- **The fast path isn't empty:** if every element finishes without an error, some budget lets the frames answer.
- **The tie to *Order*:** turn each call into `spawn` and each first use of an answer into `fetch`. Julia's depth-first order is one order of that program, and a program that writes nothing has no race. So every order gives what the frames give. (For one element that answers.)

## What the proof corrected in the first draft of this page

1. The draft said that calls of *different* activations may always share a frame. That is false if the body stores: with `g(n) = (mem[0] = n; f())` and `f() = mem[0]`, Julia gives 1, 2 and a frame gives 2, 2.
2. The draft forbade writes in the callees and between the calls. A write before the first call does harm too: the fallback runs it again.

## What it doesn't cover

- **Writes that don't race,** such as the two halves of a sort. *Order* allows them; this rule refuses them. A check while running (`Owned`) would be the way, with a log to undo them before a fallback.
- Loops and `try` in the body, several functions that call each other, and the code of a real engine.
