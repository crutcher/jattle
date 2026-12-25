# What real code asks of `definition`'s shapes

Measured on the kernel, over 203 of the 204 conformance programs (without `many_methods`), whose every step it takes itself: Base's `println`, Julia's own parser, lowerer and, in 14 programs, type inference. Read against `SHAPES.md` as of 12:50 UTC.

| Shape | What the programs do | Verdict |
|---|---|---|
| "A number doesn't turn back into a pointer. Tell me if a real program needs it" | **None does.** 5,088 times a `Cstring` becomes a `Ptr{UInt8}` (6 programs, `strings/cstring.jl:33`): a type of its own that wraps a pointer, not a number. `definition` has to give `Cstring` and `Cwstring` the value `ptr` | holds, with one more pointer type |
| "Only raw pointers need bytes: they go through a function from cells to bytes" | 1.36 million one-byte loads, and in 190 programs loads of 4 and 8 bytes at once from a string's bytes, at places that aren't multiples of 4 or 8 (`load_le` in `hashing.jl:310`: every hash of a string or symbol) | needed from the first `println` on, so the wide load should be there early |
| "Layout records: their place is their content" | `unsafe_load(Ptr{DataTypeLayout})` 319,712 times, in every program, about 1,500 a program: `datatype_alignment`, `elsize`, `isbitstype` and friends | holds; but it is the hottest of the odd paths, so it has to be cheap |
| "Types are terms; asking about a type makes nothing" | The lowerer and `show` read types as *objects*: `T.name.wrapper`, `T.parameters` (a `SimpleVector`), `T.name.names`, `T.hash`, `T.flags`, `T.super`. A `getfield` on a type has to compute each of them | holds, at the price of a table: field of `DataType`, `TypeName`, `UnionAll`, `TypeVar`, `Union`, and `Method` |
| "A question writes nothing: no method instance, no cache is in the state" | Type inference as data writes `mi.cache`, `CodeInstance`s and backedges all the time, and reads them back. So does `methods(f)` with `Method.specializations` | **awkward.** Either inference stands outside of the state, as a question with an answer, or the objects that it writes are ordinary objects of its own |
| (not in the shapes) | **`return_type` is visible.** `collect` of a generator, `[f(x) for x in xs]` and `f.(xs)` ask Julia's inference for a type, and an empty result shows the answer: `typeof([x + 1 for x in Int[]])`. The answer depends on rc1's inference, down to its heuristics | **a decision:** see below |
| "An immutable value has no address" | Nothing in these programs takes the address of an immutable value, except through `Ref` | holds |
| "Finalizers are the prelude's" | The kernel never ran one, and no program noticed | holds |
| "Limits aren't here" | One program catches `StackOverflowError`. The kernel throws it at 200,000 frames, and rc1 at a depth that depends on the machine | holds; the limit is an input |

**The one thing that has no place in the shapes yet is the answer of inference.** What the kernel does: a pending answer that is worked out only if somebody looks (most programs never do), by running Julia's own inference as ordinary code. For the definition there are three ways:

- **A. An input.** `return_type(f, T)` is a request to the outside, and any type that holds all results is a legal answer. Honest and small; then what an empty comprehension's element type is, isn't fixed by the definition.
- **B. Julia's own inference as data**, as the kernel does it. Fixed to the bit and slow (1 to 15 seconds an answer), and it needs method instances and caches as objects.
- **C. `Any`, or the join of what came.** Simple and wrong: programs print it.

My pick for the definition is A, with B as the way to check what rc1 answers.

**What was awkward in the kernel's own shapes** (one flat memory in rc1's layout): two forms of one value, held in a register or as an object, meet at every C function, and most of my own mistakes were there (a type's parameter that is a plain `0`, a `false` in an `IdDict`). `definition`'s values, which carry their type in the reference, don't have that problem. What rc1's layout paid for: C functions could be ported line by line, and all code that reads types as objects just worked.
