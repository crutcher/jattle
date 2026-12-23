# Cut the search

**Signal:** `prove a part of the goal as a lemma of its own, with fewer hypotheses in reach`, or
`grind` giving up on a goal that is true from its facts.

**Move**, in order, stopping at the first that works:
1. **Typed steps.** Split the goal into `let s : a ≡ b = grind (facts) in …`, each step with only the
   facts it needs.
2. **`grind only (…)`.** It reads only the facts named, not the whole local context.
3. **Compose by hand.** Write the equality as a chain: `fact ∙ ap (λ x. f x) link ∙ …`, with `sym` where
   a link runs the other way. No search at all.
4. If even a step of the chain makes the tactic unfold something huge, the problem is what unfolds,
   not the search: see [Choose what unfolds](choose-what-unfolds.md).

**Why it works:** `grind` saturates everything in reach. Fewer facts, or none, leave it less to unfold.
`ap` and `∙` are checked by conversion only, so they never run out of budget, though they need
every link named.

**Example:** #822, the `e2` steps in `crates/verne/eval/proofs/Reflect.antt`. `grind only` still ran
out, because it unfolded `materialize_all` on the fuel constant. The composed form passed:
`known.materialize_all.ensures.value ∙ ap (λ hh. materialize_all 1152921504606846976 hh [] …) hd ∙ ap (λ f. materialize_all f … ) (sym print_fuel-is)`.

**When it doesn't work:** a link isn't available as a fact at all. Read the facts again
([Read before answering](read-before-answering.md)), or add the missing `ensures`.
