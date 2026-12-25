# Lanes: what is proved, what isn't, and which way to go

**Proved,** in `src/Lanes.antt`, without an axiom:

- Lanes that don't clash may take turns verb by verb in any order, and end as if done one after the other. What a lane touches is read off a run of it alone, from the state before all of them.
- So a loop may be done in lanes. If each lane begins with the count and the task's record that the one before it ended with, the definition gets to the same state by making the loop's moves in order, with the same names and addresses. Tried on rc1's code for `for i in 1:4; v[i] = Spot(i * i); end`: 554 moves, as four lanes that take turns.

**No object has to be renamed.** The count that a lane begins with is an argument of the theorem. The lane itself needs it only if its program looks at a name as a number: the `objectid` of a mutable object, or an address as an integer. Otherwise an engine makes each lane's objects in a buffer of its own, and `decode` adds up the counts of the lanes before it. So the prefix sum belongs to the proof, until someone asks. What a loop carries along is such an argument too: an integer sum may be added up as a tree. A float's may not, since there the order shows.

**Not proved:** that lanes which name their objects `made (lane j) k` do the same as the loop, up to a renaming, the addresses and the makers. For programs that ask for such a number it's false. For all others I think it's true. A proof needs that every verb commutes with a renaming, and then every function that takes or gives a value, for names are in values, frames and types: a lemma for each row, and for most functions in half of the files. Univalence gives them all for free, but only if names are a parameter of the definition with nothing but equality. Then new names come from a supply in the state (now `made`), maps are functions (now lists in the order of the names), and names as digits (`Written.antt`) are a verb of their own.

**I'd go the first way:** it changes nothing in the definition, and gives equality where a renaming gives likeness. A renaming pays only if lanes are to outlive their loop.

**What still clashes:** a lane that begins a task, with others that begin one or make an object; one that looks up an address (`whose`), with others that make an object; and two that each need a new stretch of addresses. An iteration that waits for the world, gives way or throws out of the loop ends the batch.
