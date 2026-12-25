# Trees or data?

*A verdict of one page. Do we need a tree as the definition of what a program means, or is a step function on plain data enough, with trees grown from it?*

**Verdict: the step on plain data is the definition. A tree is a view of it, grown by one function, for the places where one method body stands for another.**

## What was measured

Three facts about real lowered code on the real machine: a loop that sums (`sum_to`), a nested call (`f` calls `g`, and only `g`'s fact may be used), a recursion (`count`). Three fresh agents proved them, each in one way, and none saw another's work. All three started from one file of 389 lines with every single move already proved. Lines are counted without blanks, comments and imports, by one rule for all.

| | Plain data: some moves lead from one state to another | The tree of the whole run | A body's own tree, calls as nodes |
|---|---|---|---|
| Toolkit, once | 51 | 73 | 73 |
| The loop | 22 | 28 | 29 |
| `g`, and `f` that calls it | 18 | 18 | 43 |
| The recursion | 17 | 18 | 48 |
| **All, in lines (characters)** | **108 (9,800)** | **137 (11,400)** | **197 (16,600)** |
| Minutes of proving, after 3 to 5 of reading | 10 | 10 | 14 |
| Runs of the checker until all was proved | 13 | 17 | 16 |

One try each, by one kind of agent: a hint, and no experiment. The clean sheet's own test was: grow trees from the step if data takes *three times* the lines. It takes fewer. I had forecast that bodies' trees would be the shortest for the call and the recursion, and they were the longest: a return is no move there, so each caller's side needs a proof of its own.

More from tonight:

- **RFC 12's *honest* and *monotone*, for every limit at once:** 51 lines over data (`Hosts.antt`), 76 over trees (`Limits.antt`), and those rest on 110 lines about looks and 285 about how the tree is grown. Over data the theorem says more: a larger limit goes on from the very state where the smaller one stopped.
- **Engines that take other steps:** 146 lines over data, once and for every such engine (`Engines.antt`). I had expected this to need trees. Session `definition` proved the same for its new step tonight, also over data (291 lines), without knowing of mine.
- **Twenty functions of Julia's `Base`,** proved by session `prove-base` over a step on plain data, with loops, calls, errors and memory, in 1 to 11 minutes each.

## What each way can't say

| | Plain data | Whole run's tree | Bodies' trees |
|---|---|---|---|
| Two engines with other silent steps | yes, by a relation between their states | not as an equation: silent steps count. "Every look at one is a look at the other" does it (`StandIn.antt`) | the same |
| One body, whatever its callees do | only "if the callee gives this, then" | **yes**, by what a call means (`call-is`) | **yes, and this is what it is for** |
| A program that never ends | for every number of moves; no single object | **one object** (`up-never-ends`) | one object |
| Saving a run half-way | **yes: the state is the save** | no: a tree holds functions | no |

## The strongest case against this verdict

**The measurement favours data by its choice of facts.** All three are about calls that end and whose callees are known. RFC 02's promise is another one: whichever engine runs a body, no program sees a difference. With trees, a body has a meaning, two bodies share it or not, and `call-is` carries that to every caller. Over data there are only runs through a body, one for each thing that a callee may do. And our programs ask nothing yet. Once they read input and wait for other tasks, a tree holds all answers at once, where data needs "for every host" in each statement.

**So I tried what trees are for.** Take a program with `twice(f, x) = (y = f(x); f(y))`, and an engine that runs `f(f(x))` instead, both as Verne lowers them. Nobody can tell the difference, at any call, whatever `f` is, and whether it returns, throws, prints or never ends (`twice-replaced`, `Replaced.antt`, *proved*). The law behind it took 91 lines (`Respects.antt`), two tables of bodies under one program 407 (`Tables.antt`; most of it walks through dispatch and its error texts, and would be needed over data too), and the example 151. All of it took about an hour. Trees are good at this. I didn't try it over data: there the callee may do anything for ever, so it would take a relation between whole stacks (*guess*: more lines).

My answer: the two work together, and each does what it is good at. Facts about a body are proved over data, and one theorem carries them to its callers: two bodies that were proved to end alike, from one process, may stand in for each other at any call (`swap`, `StandIn.antt`, *proved*; its first use is `same(x) = x` for `same(x) = (y = x; y)`). The trees stand in the middle of such a proof, grown from the step. The reverse way doesn't work: from a tree nobody gets a state to save, to show, or to run on a GPU.

## What would change my mind

- **If most of what we state next is about one body, whatever its callees do:** inlining, compiled code, a `Base` function replaced by our own proved Rattle. Then statements should speak of trees, and the step is only how we grow them. Both laws for it are proved now, so this way is open.
- **If programs with input or tasks** make "for every host" the longest part of each statement.

The proofs that were measured are in [measured/](measured/): `Data`, `WholeRun` and `Bodies`, all three on `Common`. They aren't part of any build; to check one, put it and `Common.antt` into `crates/verne/eval/lemmas` as `Way.antt`, and name both in `specs/Lemmas.antt`.
