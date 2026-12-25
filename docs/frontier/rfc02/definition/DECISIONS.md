# Decisions that are expensive to reverse

Each has my pick, the best case that I can make against it, and what going back would cost. **1, 3 and 8 are the ones to talk about.**

| | My pick | The best case against it | Going back |
|---|---|---|---|
| **1. What a value is** | A tree. Bytes exist only for raw pointers, through a function | Julia's own code is written against bytes: `push!` reads a struct's layout record through a pointer, every `BigFloat` holds a pointer to itself, IO buffers are Strings seen as Memory. Both red teams found most of their holes in the layer between, 550 lines. With bytes everywhere there is no layer | New state, new proofs. Weeks |
| **2. When an object gets its number** | When it's made, from its task's own stretch of addresses | Few programs ask for one, and every proof about a loop that allocates has to carry the numbers along. An engine needn't: it can work a number out when a program asks ([LANES.md](LANES.md)) | One verb and two theorems. Days, but only while no engine relies on it |
| **3. Where rc1 answers differently from one machine, or one optimizer, to the next** | The definition picks one answer, and says which: `muladd` is fused; there is one NaN, without a sign, where x86 gives `0.0/0.0` one that `signbit` sees and an M2 doesn't; a float that doesn't fit an integer gives the number's lowest bits, as rc1's own C code does; `@simd` sums run in order; `objectid` of a type is ours | Then Verne isn't "what Julia prints" on those programs, and somebody will call it a bug. The other way is to stop as "undefined", which is more honest and stops real programs | Each is a line. Cheap now, dear once programs rely on it |
| **4. Worlds** | World `w` is the first `w` events of one list, and a definition clashes with every question about definitions | A method defined in one task stops all others from being reordered with it, though nearly none cares. Finer: clash only by name or by function | Finer touches, the same theorems |
| **5. C's calls back into Julia** | They are Julia code in a prelude of ours, which belongs to the definition | A reader has to trust Julia code to know what Julia is, and the prelude is a file of ours that a program can see in a stack trace. The other way is a continuation in the state | A second kind of frame in every theorem |
| **6. Collection** | The definition never collects. That a finalizer ran early, or a weak reference was emptied, is an input from outside | An engine can then say so when it isn't true, and nothing in the definition stops it: the check that nothing reaches the object is the engine's own theorem | An input more or less |
| **7. An answer from outside** | The statement runs again, with the answer in hand | What it read before asking, it reads again, and another task may have changed it. If the request then isn't the same, the run ends as undefined: in C it's a race too | The rows that ask, 20 now |
| **8. Method choice** | rc1's own rules, followed case by case, also where they have no meaning that one could state | A definition that nobody can explain isn't one. The cold reader needed eleven hours for what were 950 lines then and are 1,300 now, and could say what each does, and not what the whole means. And rc1 contradicts itself: it says `A <: B` for some A and B where a value of A isn't in B (we don't follow it there). We could define an order that one sentence states, and stop where rc1's differs | Two files. Nothing else knows how a method is chosen |
| **9. Limits** | Outside the step, in the host's hands (RFC 12). A program sees one only if the host throws it in, and then it's in the log | Julia programs do catch `StackOverflowError`, and by default Verne stops them | A setting of the host |
| **10. Bounds** | Every access is checked. `@boundscheck` always runs and `@inbounds` means nothing | rc1 leaves the checks out in most of `Base`'s loops. A program that is wrong only there prints garbage in Julia, and throws here. And a proof carries checks that no engine makes | One row that answers `true` |
| **11. What can be observed** | The requests, in order, and the ending | Time and memory use can be seen too, and a program can print an address: ours are the same every time, and never rc1's | – |

## Where it answers otherwise than rc1, on purpose

Everywhere else a different answer is a mistake of ours. What we can't say yet ends the run with a reason.

| | rc1 | Here |
|---|---|---|
| **Numbers** | `0.0/0.0` has a sign on x86, and not on an M2; a float that doesn't fit an integer gives what the processor or the interpreter does; `muladd` rounds once or twice; `@simd` may add in any order | One NaN, without a sign; the lowest bits of the number, as rc1's own C code; once; in order |
| **Identity** | `objectid` of a type, a function or a struct depends on how Julia was built, and so does the order of a `Dict` or `Set` with such keys | Our own number, the same every time. For numbers, strings and symbols it's rc1's |
| **Memory** | New plain memory is garbage, also what `malloc` gives; memory after `free` is anybody's; all empty `Memory{T}` are one object; addresses change from run to run, and large arrays begin at a multiple of 64 | Zeros; freed memory stays as it was; each is an object of its own; the same in every run, and a multiple of 16 |
| **Bounds** | `@inbounds` and `@boundscheck` leave checks out | Always checked |
| **The machine** | What the processor supports; subnormal numbers can be switched off; as many threads as asked for | It supports nothing special and refuses the switch; one thread, as with `--threads=1,0` |
| **rc1's compiler against its own runtime** | Cases where compiled code answers otherwise than the same call at run time: `isdefinedglobal(m, x, false)`, splatting an array that was just changed, `strcmp`'s distance, `compilerbarrier(:bad, x)`, dividing and counting zeros on `Bool`. And `invoke(tuple, Tuple{Int}, 1)`, which hangs the compiler | The runtime's answer |
| **An image** | – | A `Dict` or `Set` that `Base` made when it was built, with types or functions as keys, isn't in an image: it's laid out by rc1's numbers. An `IdDict` is written so that any number finds its way |
| **What inference says** | `Base.return_types` and its like about something that the program just made | `Any`, which is always true |
| **Subtypes that are none** | `Tuple{T,S} where {T<:Union{Nothing,Int}, S<:T}` is a subtype of `Tuple{Union{Int,T}, Union{Nothing,T}} where T`, though `(nothing, 1)` is only in the first | No |
| **Small** | `Vararg` and `Vararg{Any}` are two values; deprecations and some conflicts print a warning; code from `eval` has lines; a session begins in a world of about 40,000; a C call that declares another result type than the function has gives what's left in the register, and one whose argument isn't of the declared type, since `unsafe_convert` gave another, is a `TypeError` | One value; no deprecation warnings, and a conflict that would warn stops; line 0 in a stack trace; world numbers are counts of events, a few hundred in a test's image; a number of the declared type, or `nothing` if the function gives nothing; the argument is taken as it is, and mostly the run stops |

## What isn't decided here

- **Trees or data** as the meaning of a run belongs to `meaning`. Here a run is moves on plain data, and [src/Meaning.antt](src/Meaning.antt) grows the thin tree of requests from it.
- **How much of rc1's 656 C functions to define.** `Base`'s sources name so many. The table has the 263 that programs reached or that I needed, and 150 of those are written. Of the others most are other people's libraries (libuv, GMP, MPFR, PCRE) or Windows. The question for each library: requests to the host, or code of ours?
