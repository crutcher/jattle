# State each case once

**Signal:** several goals, often in different functions or crates, each needing the same unfolding of
one spec function, and `grind` straining on all of them.

**Move:**
1. For each case of the spec function, state a lemma whose hypotheses select the case and whose
   conclusion is the case's result:
   `run_builtin-some : … → b.proc_op (b.op_of n) ≡ false → heap_args (Process.heap p) n vs ≡ some ws → rf.run_builtin n vs p ≡ (b.call_full n ws, printed (b.printed n ws) p)`.
2. Prove each lemma by rewriting with its hypotheses: `rw (pf, e) refl`.
3. In every answer, establish the hypotheses as typed steps, apply the lemma, and finish with
   `grind only (r, …)`, which never has to look inside the spec function.

**Why it works:** the unfolding is done once, in a context with nothing else in reach, rather than
inside every goal, where it competes with every other fact. The answers shrink to linking facts.

**Example:** #822, `crates/verne/eval/proofs/Reflect.antt`: `run_builtin-some`/`-none` and
`named_call-some`/`-none` carry all eight answers for `run_builtin` and the tree evaluator's
`named_call`.

**When it doesn't work:** the hypotheses themselves won't come out of `grind`. Build them link by link
([Cut the search](cut-the-search.md)).
