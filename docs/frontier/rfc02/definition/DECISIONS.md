# Decisions that are expensive to reverse

Each has my pick, the best case that I can make against it, and what going back would cost. The first three are the ones to talk about.

| | My pick | The best case against it | Going back |
|---|---|---|---|
| **1. What a value is** | A tree. Bytes exist only for raw pointers, through a function | Julia's own code is written against bytes: `push!` reads a struct's layout record through a pointer, every `BigFloat` holds a pointer to itself, IO buffers are Strings seen as Memory. The red team's worst holes were all in the layer between. With bytes everywhere there is no layer | New state, new proofs. Weeks |
| **2. When an object gets its number** | When it's made, from its task's own stretch of addresses | Few programs ask for one, and all engines pay: 8 bytes an object, a prefix sum on a GPU | One verb and two theorems. Days, but only while no engine relies on it |
| **3. Where rc1 answers differently from one machine, or one optimizer, to the next** | The definition picks one answer, and says which: `muladd` is fused, there is one NaN, a float that doesn't fit an integer goes to the nearest end, `@simd` sums run in order, `objectid` of a type is ours | Then Verne isn't "what Julia prints" on those programs, and somebody will call it a bug. The other way is to stop as "undefined", which is more honest and stops real programs | Each is a line. Cheap now, dear once programs rely on it |
| **4. Worlds** | World `w` is the first `w` events of one list, and a definition clashes with every question about definitions | A method defined in one task stops all others from being reordered with it, though nearly none cares. Finer: clash only by name or by function | Finer touches, the same theorems |
| **5. C's calls back into Julia** | They are Julia code in a prelude of ours, which belongs to the definition | A reader has to trust Julia code to know what Julia is, and the prelude is a file of ours that a program can see in a stack trace. The other way is a continuation in the state | A second kind of frame in every theorem |
| **6. Collection** | The definition never collects. That a finalizer ran early, or a weak reference was emptied, is an input from outside | An engine can then say so when it isn't true, and nothing in the definition stops it: the check that nothing reaches the object is the engine's own theorem | An input more or less |
| **7. An answer from outside** | The statement runs again, with the answer in hand | What it read before asking, it reads again, and another task may have changed it. So a row has to ask before it reads anything that it won't read again | The rows that ask, about 25 now |
| **8. Method choice** | rc1's own rules, followed case by case, also where they have no meaning that one could state | A definition that nobody can explain isn't one. We could define a cleaner order, and stop where rc1's differs | 400 lines in one file |
| **9. Limits** | Outside the step, in the host's hands (RFC 12). A program sees one only if the host throws it in, and then it's in the log | Julia programs do catch `StackOverflowError`, and by default Verne stops them | A setting of the host |
| **10. What can be observed** | The requests, in order, and the ending | Time and memory use can be seen too, and a program can print an address: ours are the same every time, and never rc1's | – |

## What isn't decided here

- **Trees or data** as the meaning of a run belongs to `meaning`. Here a run is moves on plain data, and [src/Meaning.antt](src/Meaning.antt) grows the thin tree of requests from it.
- **How much of rc1's 656 C functions to define.** `Base`'s sources name so many. The table has the 248 that programs reached or that I needed. Of the others most are other people's libraries (libuv, GMP, MPFR, PCRE) or Windows. The question for each library: requests to the host, or code of ours?
