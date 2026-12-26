# Lanes: what is proved, what isn't, and which way to go

**Proved,** in `src/Lanes.antt`, without an axiom:

- Lanes that don't clash may take turns verb by verb in any order, and end as if done one after the other. What a lane touches is read off a run of it alone, from the state before all of them.
- So a loop may be done in lanes. If each lane begins with the count and the task's record that the one before it ended with, the definition gets to the same state by making the loop's moves in order, with the same names and addresses. Tried on rc1's code for `for i in 1:4; v[i] = Spot(i * i); end`: 554 moves, as four lanes that take turns.

**No object has to be renamed.** The count that a lane begins with is an argument of the theorem. An engine can count earlier allocations to recover that number. Public identities and addresses instead depend on which questions have already been asked.

A theorem for arbitrary renamings would also have to account for names in frames, types and values. The current loop theorem requires the same names.

**I'd go the first way:** it changes nothing in the definition, and gives equality where a renaming gives likeness. A renaming pays only if lanes are to outlive their loop.

**What still clashes?** A lane that publishes a number clashes with every other touch. Looking up an address clashes with making an object. Starting tasks can also clash with allocations or other starts. A host wait, yield or throw out of the loop ends the batch.
