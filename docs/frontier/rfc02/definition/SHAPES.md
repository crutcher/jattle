# The shapes: what a running Julia program is

2026-12-25, session `definition`. The file is [src/State.antt](src/State.antt) (280 lines), the moves are in [src/Step.antt](src/Step.antt), and `./check.sh` checks it all in seconds. Changed since the first version: see the end. This page says why it looks like that, and what lost. **Firm** means that I'd defend it; **open** may still change tonight, with a line on the board.

**In one paragraph.** A state is plain data, with no function in it. It has *objects* by name, *tasks* by name, one numbered list of *definitions*, and the *threads* that run tasks. The step moves one thread by one statement. It reaches objects only through four verbs (read a cell, write a cell, look at what never changes, make an object), so what a primitive touches can be read off, and theorems about order and collection are proved once and not for each primitive. The outside is reached through one door: the task waits with a request, and the answer is an input.

| | The shape | Why, and what lost | |
|---|---|---|---|
| **Value** | `bits T n`, `struct T fields`, `ref T name`, `item` (a `MemoryRef`), `ptr`, `sym`, `typ`, `def` | An immutable value is a tree with no address, so `===` is equality. *Lost:* everything as bytes, as in C. One idea less, but each field read goes through a layout, and each proof about `Base` with it | firm |
| **Object** | `{ type, address, cells }`. A mutable struct's cells are its fields, a `Memory`'s its elements, a `String`'s its bytes and a zero byte | One verb reads all three. Only raw pointers need bytes: they go through a function from cells to bytes. A `String` *is* an object, since `Base` writes its bytes through a pointer after making it | firm |
| **The type stands in the reference** | `ref T name` | So dispatch reads no memory. And a `Memory` made over a `String` (`unsafe_wrap`, `StringVector`) is the same object seen at another type: `ref (Memory{UInt8}) r` and `ref String r` share their bytes, as in C, with no extra case. A `String`'s last cell, the zero byte, isn't an element | firm |
| **An object's name** | `made task n`: the `n`th object that this task made. A task is an object, so a child is named by its parent and a count | Two tasks can't pick the same name, so two allocations commute with no invariant. *Lost:* the heap's length (any two allocations clash); an address as the name (needs "the stretches are apart" everywhere, and a task that runs out of addresses couldn't allocate) | firm |
| **Pointer** | `ptr T place offset`; a place is an object, a symbol's letters, a type's layout record, a C function, or nowhere | Symbols and layout records have an address without being in the state: their place *is* their content. *Lost:* a pointer as a number. Then each symbol and layout needs a number, so asking for one writes a table, and any two tasks clash there | firm |
| **Address as a number** | Each object gets one when it's made, from its task's stretch, laid end to end. A child takes a part of its parent's stretch | `Base` compares pointers as numbers, even with `C_NULL`. Same on every run and engine, never reused, distinct. If a stretch is full, objects get none, and only a program that asks for the number ends, with a limit. *A number doesn't turn back into a pointer:* reading through one ends "undefined". Tell me if a real program needs it | open |
| **Types** | Terms: a declaration's number and parameters. `super`, field types and layouts are *computed* from the declaration | Asking about a type makes nothing and writes nothing. rc1 itself now makes struct types whole, in one call (`jl_resolve_typegroup`). *Lost:* types as objects: every question would read the heap | firm |
| **Definitions, worlds** | One list of events that only grows: a method added, a name given a meaning, a `using`. **World `w` is the first `w` events** | "A definition can't change an older world" then holds by itself, with no ranges to keep right. `min_world` and `max_world` are computed for the programs that ask. *Lost:* ranges on each entry, as in C: an engine's index | firm |
| **What a question may write** | Nothing: no interned type, dispatch cache, method instance, or looked-up binding is in the state | Two calls commute. *They clash with a definition* made meanwhile by another task: any definition, for simplicity | firm |
| **Global** | A name means a constant, or an object with one cell | A global is read and written with the same verbs as any object | firm |
| **Frame** | body, place, slots, statement values, static parameters, handlers, world. The body stands in it whole | No store of code, no identity for code; a thunk from `eval` needs no home. An engine shares it. *Lost:* a number into a code store | firm |
| **Return** | A caller stands at its statement; the callee's value goes where that statement puts it. No "what to do next" is stored | Some of rc1's C functions call back into Julia: splatting an iterator, `modifyfield!`, a generator, a task's first call, the wait for events, exit hooks and finalizers. Each is a dozen lines of *Julia* here, in [a prelude of ours](prelude/Prelude.jl): ordinary code with ordinary frames. *Lost:* a stack of continuations: a second kind of frame in every theorem | firm; the list is open |
| **Finalizer, weak reference** | Not in the state. The prelude keeps one list of finalizers, as ordinary objects. The definition never collects, so they run when `finalize` or the program's end asks. That the collector ran one earlier, or emptied a `WeakRef`, is something that *happens*, so it's an event from outside | An engine that collects reports such an event only when nothing can reach the object. *Lost:* collection as a move of the definition: then every program's meaning would depend on when it runs | open |
| **Task** | frames, what it does next (its statement, a pending call, or waiting for an answer), exceptions being handled, scope. Its counter and stretch of addresses stand apart, as a *maker*, since a lane of a loop could be one too. What `Base` sees of it (`result`, `_state`, random numbers) are cells of its object | `Base`'s own scheduler is Julia code over a switch, so no scheduler is defined here | firm |
| **Request** | Plain data out, plain data in. **The statement then runs again, with the answer in hand** | Nothing has to be remembered but the request. *Lost:* a stored continuation, which is a function | firm |
| **Ending** | `returned v` (the first call came back), `exits n`, `uncaught e`, or `stops why`: unsupported, gave up, undefined | `Stop` isn't a value and no function makes one of it, so no handler can receive it. **Limits aren't here:** the step doesn't know them; whoever drives it counts, and may stop | firm |

## Two questions that this settles

**A limit that a program can catch?** Take `f(n) = f(n+1) + 1` and `try f(0) catch e; "deep" end`. *Limits outside:* the run is cut, says "too deep", and prints nothing. *A limit as an input:* the world throws `StackOverflowError` into the task at move `k`; the log holds `k`; the program prints "deep"; any engine with that log prints it too. The second needs one input, "throw this into that task", and Ctrl-C needs the same one. **So both exist, and which one a host uses is the host's policy.** The default is to stop. Then "larger limits change nothing" holds for every run whose log is empty.

**Do two steps commute?** For two tasks: yes, unless one writes a cell that the other reads or writes, or one defines something while the other asks. For two iterations of one loop: they share a counter, so only up to the names of what they make. A block engine can give each lane its own maker, as if it were a child task, and rename at the end.

## What `kernel` can rely on

- **Observable:** the requests in order, and the ending. An engine may represent all the rest as it likes; the count `made` and the address are the two numbers that it has to keep.
- A `Memory` of plain data starts as zero bytes, not as garbage. A field that `new` left out is a `gap` if it could be undefined in Julia, and zero bytes if it's plain data.
- `intrinsics` ([src/Names.antt](src/Names.antt)) is in rc1's order: an intrinsic's bits are its place there.
- In doubt, stop with a `Stop`. Never return a plausible value.

**May still change tonight:** the form of `Request`; exports and deprecation of a name; what a `Binding` or `BindingPartition` looks like as a value.

## Changed since the first version (12:40 UTC)

- `State.makers`: counters and address stretches moved out of `Task` into a map of their own. `Task.doing` says what a task does next.
- `Place.native` is now `entry`. `Ending.returned`. `Input` is what one move may get from outside: nothing, an answer, or an exception to throw.
- `Kind.boxed`: an immutable struct that contains itself. rc1 always keeps it behind a pointer, and the layout of everything around it depends on that.
- 12:50: finalizers left the task: they are the prelude's own data. A task's first call is the prelude's `start_task(t)`, which never comes back, so only the main task's stack can empty.
- 12:50: code that a program makes (`eval`, a method definition, a generator's `CodeInfo`) is an object like any other, and is read once, when it's used ([src/Code.antt](src/Code.antt)). Changing the object later changes nothing.
- A symbol's letters, a layout record and a C function have a number too, if a program asks: made from what they are, in the upper half of the addresses, so it's the same everywhere and never an object's.
