# Copy a sibling, then audit it

**Signal:** a new form that looks like one that already exists: a new head beside `Curly`, a new
builtin beside `isa`, a new `-any` lemma beside `tuple-any`. Copying the sibling's spec, code, proofs
and answers is the fast way in.

**Move:**
1. Find the sibling's whole footprint first: its commit (`git log --grep '#N'`), then
   `git show COMMIT --stat` and the diff of each file. That diff is the checklist of places to touch.
2. Copy it, renaming as you go.
3. **Audit every guard and side condition you copied.** For each one, say why it applies to the new
   form. If you can't, drop it. A copied guard proves and passes conformance, but refuses programs
   that used to run.
4. Compare a few programs against `main` as well as against Julia. A guard that refuses more than
   before shows up as a new refusal, not as a difference from Julia.

**Why it works:** the sibling's diff lists every place the prover and the checks expect a change,
so nothing is forgotten. A guard needs auditing because it was written for the sibling's syntax.
The proofs don't check that a guard is needed, only that it is consistent.

**Example:** #831, the `.` node's setter, copied from `Curly` (#808). `Curly`'s and `Tuple`'s
`has_assign` guard exists because `(x = 1, …)` is a named tuple. Copied to the `.` node, it refused
`a.x = b = 3`, which `main` ran. Only a comparison against `main` showed it (spill 056). Dropping
the guard needed `Supp`'s `.` case to be `Each (P c) args`, as a call's is.

**When it doesn't work:** the sibling's shape doesn't fit, as when the setter's result is an operand
rather than the call's temporary. Then generalize the sibling's lemma over what differs, instead of
copying it (`vcall-by` became `vcall-res-by`, #831).
