# Three shapes for RFC 01, 02 and 12 together

*One page for the morning's talk. What is proved stands in [LOG.md](LOG.md); the numbers behind the choice in [TREES-OR-DATA.md](TREES-OR-DATA.md).*

The three RFCs ask one question from three sides: **what is a run, and who may stop it?** RFC 01: how a run ends. RFC 02: what a program means. RFC 12: what a limit may do.

## What holds in every shape

- **Three kinds of ending, one type** (`End`, `cli/proofs/Endings.antt`): Julia's own (finished, a parse or lowering error, an uncaught exception); the edge of our definition (not supported, a type question gave up); too little of something, and of what (moves, callers, nesting, source, memory). A fourth, "an effect wasn't performed", belongs to the host.
- **A limit is a question that the host asks between two steps.** The step doesn't know it. Then *honest* and *monotone* hold for every such limit at once, also for one that we haven't thought of (`eval/lemmas/Hosts.antt`, 51 lines, *proved*). But one step can do any amount of work today (print a huge value, copy a huge struct). So a step must be small, or ask on its way, or memory and time stay outside of every theorem.
- **The fuel should count up, in the host's notes.** Today it counts down inside the state. So more fuel is another state, and 169 lines (`Fuel.antt`) say that this doesn't matter.
- **Limit the resource, not a stand-in for it.** Today's `fits` multiplies 200,000 calls by 4,096 bytes of native stack. On the stackless machine a waiting caller costs 1.4 KB and 141 bytes for each local, so 200,000 calls are 0.3 GB for a small function and 11.5 GB for one with 400 locals (*ran* at up to 25,000 calls, the rest by the same slope). If the host counts the cells that wait, *fit* is the test itself, and what a cell weighs is known at compile time.

## Shape 1: the step is the definition, and hosts stand around it

`step : State → goes on | asks | ended`, all plain data. A host drives it: it answers, writes, counts, stops, saves. A tree is grown from the step where a statement needs one, in lemma files.

- **Easy:** saving a run, walking back, blocks of lanes, a GPU, limits, tasks. Proofs about programs: twenty functions of `Base` were proved over such a step tonight, in 1 to 11 minutes each. The definition computes in the checker, and a reader can follow it with a finger.
- **Not as hard as I thought:** two engines that take different steps. An engine has states of its own, each of which stands for one of the machine's, and its turn is one or more of the machine's moves. Then it writes nothing else and ends in the same way: 146 lines, once, for every such engine (`eval/lemmas/Engines.antt`, *proved*).
- **Hard:** what a method body means *by itself*, whatever its callees do. A run goes through the callee's moves, so a fact about a caller must say what each callee does. That is where a tree helps: bodies that mean the same make programs that mean the same (`eval/lemmas/Respects.antt`, *proved*), so an engine may run `f(f(x))` where the program says `y = f(x); f(y)`, at every call, whatever `f` does (`Replaced.antt`, *proved*). One theorem joins the two ways: bodies proved over data to end alike may stand in for each other at any call (`swap`, `StandIn.antt`, *proved*).
- **RFC 01** is the type of the last answer. **RFC 12** is a record that the host reads. **RFC 02** is one theorem: every engine's output is what the step's run writes, or a beginning of it.

## Shape 2: trees are the definition

A statement means a tree, a body a tree with its calls as nodes, a program the closed tree. Limits and hosts are functions on trees.

- **Easy:** putting parts together is an equation (`call-is`, `close-bind`). One body alone has a meaning. An endless program is one object.
- **Hard:** a tree holds functions, so it can't be saved, shown or run. Every engine is a step function anyway, and must be tied to the tree through one. Two engines with different silent steps have different trees, so the equations hold only "up to silent steps", which is a relation again.

## Shape 3: what the branch has now

Both evaluators and today's fuel stay. A part of a run is a record with its run, its tree and four laws (`Phase`), and a file is put together from its parts.

- **Easy:** nothing shipped changes, and the headline is there. RFC 01 is then a small change: `Ended` gets a case for a limit, and `told` stops writing `uncaught` for it.
- **Hard:** four laws for each new construct, fuel inside the state, two evaluators to keep equal. Tasks, input and saving don't fit into "a run is a function of its fuel".

## My pick

**Shape 1 as the definition, with shape 3 as the bridge until the kernel runs everything.** Trees stay as a view: they are grown from the step by one function (`shown`), and the two kinds of tree are one (`tied`). So whoever needs one has it, and nobody has to believe in it. Measured on three facts, data took 108 lines, trees 137 and 197.

Three things to settle early, since they are cheap now and dear later:

1. **A call hands over the method and its arguments, not the callee's first frame.** Today `s_call` carries the frame, whose size is the callee's code's. So two methods that mean the same differ before their first step, and each theorem about a replaced body has to relate their frames first (most of `Tables.antt` does that).
2. **The step stops with a `Stop` that no handler can receive,** as `definition` has it, and today's three exceptions for limits go.
3. **Nothing that only asks may write.** Of the step's requests today, one has its law proved: output, which nothing reads back (`Trace.antt`). Reading a global, writing one, and making a cell are one function each. But every call and every `typeof` writes the type store, a cell is named by the heap's length, and printing a mutable value reads the whole heap.
