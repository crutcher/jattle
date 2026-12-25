# Trees or data?

*A verdict of one page. The question: do we need a tree as the definition of what a program means, or is a step function on plain data enough, with trees grown from it?*

**Verdict: a step on plain data is the definition. A tree is a view of it, grown by one function, and used where one body stands for another.**

## What was measured

Three facts about real lowered code on the real machine, each proved by a fresh agent that saw neither of the other two: a loop that sums (`sum_to`), a nested call (`f` calls `g`, and `g`'s fact is used as a whole), a recursion (`count`). All three had the same start: each single move, proved beforehand.

| | Plain data: some moves lead from one state to another | The tree of the whole run | A body's own tree, calls as nodes |
|---|---|---|---|
| Toolkit, once | TODO | TODO | TODO |
| Loop | TODO | TODO | TODO |
| Nested call | TODO | TODO | TODO |
| Recursion | TODO | TODO | TODO |
| Minutes in all | TODO | TODO | TODO |

Two more, from tonight:

- **RFC 12's *honest* and *monotone*, for any limit:** 50 lines over data (`Hosts.antt`), 75 over trees (`Limits.antt`), and those rest on 110 lines about looks and 285 about how the tree is grown. Over data the theorem says more: a larger limit goes on from the very state where the smaller one stopped.
- **Twenty functions of Julia's `Base`,** proved by session `prove-base` over a step on plain data, with loops, calls, errors and memory, in 1 to 11 minutes each. Nobody there asked for a tree.

## What each way can't say

TODO

## The strongest case against this verdict

TODO

## What would change my mind

TODO
