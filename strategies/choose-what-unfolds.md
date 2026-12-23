# Choose what unfolds

**Signal:**
- `grind` runs out even under `only`, because it evaluates a definition (a recursion on a large
  numeral, a long `cond` chain);
- or a definition made opaque to fix that breaks proofs downstream, which need it to compute.

**Move:**
1. Decide, per definition, who needs to see inside it:
   - `abbrev` is transparent: tactics and conversion see the body;
   - `unfoldable` is opaque unless a proof names it with an `unfolding` line.
2. Make opaque the smallest thing whose body nobody should evaluate: a large constant, typically.
   Give it a `…-is` lemma (`print_fuel-is : print_fuel ≡ 1152921504606846976`, proved with
   `unfolding print_fuel`) to link it to the code's literal.
3. Keep transparent what downstream proofs compute with, such as a function that lowering's
   refinement proof splits on.
4. Where an equality must go through the opaque constant, compose it by hand
   ([Cut the search](cut-the-search.md)).

**Why it works:** the tactic unfolds every transparent definition it meets, and a recursion on 2^60
never ends inside its budget. Opacity is all or nothing per definition, so put the boundary at the
constant rather than at the function: the function stays computable everywhere.

**Example:** #822. Making `heap_args` `unfoldable` fixed eval's answers, but broke lowering's
`named-flow` (`crates/verne/lower/proofs/Front.antt`), which needs it to compute. The swap fixed
both: `heap_args` became `abbrev` and `print_fuel` `unfoldable`. PITFALLS' entry on `keeps` (#21)
is the same trade on a predicate.

**When it doesn't work:** the expensive definition is one the downstream proof also has to evaluate.
Then state its cases once ([State each case once](state-each-case-once.md)) and let downstream cite
the lemmas.
