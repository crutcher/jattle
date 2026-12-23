# Distrust a pass

**Signal:** a proof, a new function, or a whole trial passes on the first try. Especially under
`--only PREFIX`, which may match nothing.

**Move:**
1. Check that the trial looked at it at all: its name in the output, or the `--only` prefix's count.
2. **Plant a bug in the code** that the contract should refuse (an off-by-one, a dropped check, a
   flipped condition), and see the trial refuse it. Do it from a copy, restored in a `finally` or by
   `cp` back, never by `git checkout FILE`.
3. **For a lemma, plant a false conclusion**, or drop a hypothesis from the signature. Removing a fact
   from `grind`'s list plants nothing, because `grind` reads the local context too (PITFALLS).
4. **For a checker that the difftest runs**, plant the bug in the system it checks, in the unproved
   driver, and see the difftest report differences. A checker that never fails checks nothing.
5. Record the plants in the commit message: what was planted, and what refused it.

**Why it works:** a pass means only that nothing failed. A file left out of the build, a contract
too weak to say anything, and a check that is vacuous all pass alike.

**Example:** #823. `align::aligned` passed first time under `--only align`. Dropping the glue test's
kind check was refused by the proofs. Then the difftest got its own plants: `take` keeping the
remapped kind gave 577 differences in 3,000 cases. `wellformed` gave none for the same plant, which
showed the new check sees what the old one can't.

**When it doesn't work:** the plant survives. Either the contract is too weak (strengthen it and look
again), or the spec misses a case: check it against Julia before calling the survivor equivalent
(PITFALLS, "A planted bug that survives may be a spec bug").
