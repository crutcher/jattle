# Read before answering

**Signal:** any open goal, before writing anything.

**Move:**
1. Read the goal's facts, as printed above it: `known.STEP.FIELD`, the arms' `way.STEP.FIELD`, the
   `ensures` of each call. Filter long output down to the names:
   `grep -n "FN\` has goals" -A80 OUT | grep -E "^\s+[a-zA-Z][a-zA-Z0-9_-]* :|^    goal"`.
2. Ask whether the goal follows from those facts alone. If not, no tactic will find it: strengthen a
   callee's `ensures` or an invariant (a caller never sees a body).
3. Never guess a name. To list a record's fields, cite a wrong one (`known.zzz`, `record { zzz = ⊤ }`):
   the error names every field that can be cited there.

**Why it works:** a goal sees only what is printed above it. The names are generated: no file holds
them, and they change with the code's shape (a step's name gains `-2`, `-then-…`, `-in-Some`). A
guessed name costs a whole trial, and so does a goal that is false from its facts.

**Example:** #822, `eval-named_call`'s answers. The guess was that the heap's borrow was
`known.deref-2`. A probe with `known.zzzprobe` listed the fields instead: the heap was
`deref-then-o-refs_in`, and `deref-2` was the arguments' borrow, a `List Value` where a `List Cell`
was expected.

**When it doesn't work:** the facts are there but the tactic can't combine them. See
[Cut the search](cut-the-search.md).
