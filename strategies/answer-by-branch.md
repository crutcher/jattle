# Answer by branch

**Signal:** `has goals that its tactic doesn't prove` for a `returns` goal in a function whose body
joins after an `if` or a `match`: the result is `match-x.value` or `if-x…`.

**Move:**
1. Split on the join: `elim known.match-v.branch [ | inl way ↦ … | inr way ↦ … ]`. A `match` with n arms
   nests: `inl`, `inr (inl …)`, `inr (inr (inl …))`, and so on.
2. In each arm, give `grind` that arm's facts (`way.in-Ref.is`, `way.value-is`, the calls made in it),
   plus the facts from before the join that the arm needs.
3. A catch-all arm (`_ =>`) carries a disjunction, one alternative per constructor it covers
   (`way.in_default.is`): split it too, and generate the alternatives rather than typing them
   ([Generate similar answers](generate-similar-answers.md)).

**Why it works:** after a join the tactic sees one result whose value depends on which way control
went. Each arm, on its own, is a plain equation.

**Example:** #822, `reflect-materialize-returns` (`crates/verne/eval/proofs/Reflect.antt`). Four arms
(`Ref`, `Tuple`, `Instance`, the rest); the `Ref` arm splits again on `materialize_all`'s outcome, and
the catch-all arm splits over its eight constructors.

**When it doesn't work:** every arm needs the same long chain from a spec function. Prove that chain
once: see [State each case once](state-each-case-once.md).
