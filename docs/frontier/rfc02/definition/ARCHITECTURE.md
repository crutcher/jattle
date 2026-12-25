# How the parts fit together

```
      your program                    Base, Julia's parser, its lowerer, its inference
           │                                  (Julia code: one file, the image)
           └──────────────┬───────────────────────────┘
                          ▼   all of it is input: declarations, definitions, objects
  ┌────────────────── THE DEFINITION ──────────────────┐   a request, plain data   ┌───────────────────┐
  │                                                    │ ────────────────────────▶ │ THE HOST          │
  │   State ── move (which thread, what input) ─▶ State │                           │ files, clock, C   │
  │                                                    │ ◀──────────────────────── │ the log of inputs │
  │   ends: returned · exits · uncaught · stops        │   an input, in the log    │ limits            │
  └────────────────────────────────────────────────────┘                           └───────────────────┘
        ▲ decode              ▲ decode              ▲ decode                                 │
  ┌─────┴──────┐       ┌──────┴───────┐      ┌──────┴───────┐        "stop, no room" ◀───────┘
  │ the kernel │       │ block engine │      │ lanes, a GPU │
  └────────────┘       └──────────────┘      └──────────────┘
```

1. **A running program is a value:** objects, tasks and definitions as plain data, and one *move* does a thread's next statement whole.
2. **`Base` is input.** So are Julia's parser, lowerer and inference: they are Julia code in the image, and run like yours.
3. **What is left of Julia's C code is a table of primitives,** each a small program over eleven verbs (read a cell, write one, make an object, …). So what a primitive touches can be read off, and a theorem is proved once and not for each.
4. **Where C calls back into Julia** (splatting an iterator, a generator, a task's first call, finalizers) there are 350 lines of Julia of our own, the prelude, with ordinary frames.
5. **Questions about types and methods go to a judge** that answers yes, no, or "can't tell". "Can't tell" ends the run, and is never read as "no".
6. **The outside is one door:** a task waits with a request, and the answer is an input. A run is its start and its log, the same on every engine.
7. **An engine is anything with a `decode` into this state and a proof that its steps are moves.** The promise then follows, proved once for all engines: what it printed is a beginning of what the program prints; if it ends, it ends as the program does; and with room enough it ends.
8. **Limits belong to the host.** The definition doesn't know them. A host that runs out of room stops the run, and no program can catch that. If the program is to see it, as Julia's `StackOverflowError`, the host throws it in as an input, and the log says so.
9. **"Not supported", "can't tell" and "undefined" are ways to end,** apart from Julia's exceptions: they are no values, so no handler gets one, and no plausible value stands in for them.
10. **Two threads' moves can change places if they touch nothing in common** (proved for whole moves). That is what lets an engine run tasks, and later the lanes of a loop, at the same time.

## The two decisions that I'm least sure of

**Every object gets its address, as a number, when it's made.** Then asking for the number writes nothing, and it's the same on every engine. The price: an engine keeps 8 bytes an object or works it out again, and a GPU needs a prefix sum over its lanes. *The other way:* give numbers at the first question. Nobody pays who doesn't ask, but the question writes to the state, so two tasks that ask clash. Few programs ask, so this may be the better bargain.

**Values are trees, and only raw pointers see bytes.** Then `===` is equality, and no proof about `Base` meets a layout. The price: `unsafe_load`, `reinterpret`, `BigFloat` and buffers go through a layer of 400 lines from cells to bytes and back, and that is where the red team found most of its holes. *The other way:* memory is bytes, as in C. That layer goes, and every field read in every proof goes through a layout. Going back later means a new state and new proofs, so this is the one to talk about.

Where to read on: [SHAPES.md](SHAPES.md) for the state and what lost, [DECISIONS.md](DECISIONS.md) for what is expensive to reverse, [src/State.antt](src/State.antt) and [src/Step.antt](src/Step.antt) for the thing itself.
