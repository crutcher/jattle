# Generate similar answers

**Signal:** several goals with one shape. One per clause (`returns`, `returns-clause-state`), per
branch, per function of a pair, or per constructor of a catch-all arm.

**Move:**
1. Write the first answer by hand until it passes.
2. Turn it into a template in a scratch script (Python, writing the `.antt` text), with holes for what
   varies: the function's prefix, the fact names, the lemma.
3. Generate every answer, run the trial once, and fix names from the errors. Each `has no field`
   error lists the right ones ([Read before answering](read-before-answering.md)).
4. Keep the generated text in the proof file and the script in scratch. The proof is the artifact.
5. For the alternatives of a default arm in a spec definition, use `bun tools/typescript/src/split_default_arms.ts`.

**Why it works:** most of the cost of an answer is names and plumbing, which are identical across the
family. One trial checks them all, and its errors name exactly what differs.

**Example:** #822. Eight answers (`run_builtin` and `named_call`, each `returns`/`-clause-…`, print
case and plain case) came from one generator. The first trial found the single difference, the
heap's borrow name in `named_call`. The catch-all arm of `reflect-materialize-returns` had eight
nested alternatives, generated the same way.

**When it doesn't work:** the answers differ in structure, not just names. Then
[State each case once](state-each-case-once.md) so that each answer is short enough to write by hand.
