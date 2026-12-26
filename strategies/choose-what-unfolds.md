# Choose what unfolds

**Signal:**
- `grind` runs out even under `only`, because it evaluates a definition (a recursion on a large
  numeral, a long `cond` chain);
- or a definition made opaque to fix that breaks proofs downstream, which need it to compute;
- or a crate is slow to prove although every goal passes: its `.dev` cache's records show the default
  tactic's `grind_qf` failing at its 4,000,000-step budget before `grind` proves the goal cheaply
  (`bun tools/typescript/src/proof_steps.ts CRATE` reads them; `--all` ranks every crate by these
  wasted steps, and its "Budget-outs" column counts the calls that spent the whole budget).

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

**Example:** #2304. Every parser goal of syntax that takes a step of the recursion `run` needs the
quantified `runs-step`, which `grind_qf` can't use. With `run` an `abbrev`, the default tactic's
`grind_qf` unfolded and split until its budget ran out, and only then did `grind` prove the goal in a
tenth of those steps: 60% of the crate's proof steps. lower computes parses by `refl`, so `run` had to
stay open: the parser's contracts and invariants now name `run_shut`, an `unfoldable` copy
(`run_shut = run`), with its equations (`run-zero`, `run-once`, `run-spent`, `runs-step`) in
`default_tactic`, and `run_shut-is` in the rule sets of the two functions where it meets `run`
(`parser-parse_all-default_tactic`). `grind_qf` now gives up at once; no answer changed, and the crate's
proof steps halved.

**Example:** #2385, the survey across crates. After #2381, 28% of the generated answers' steps in all
crates (384 M of 1,355 M) were failed `grind_qf` calls, and two thirds of those (256 M) were just 55
budget-outs (types 14, eval 12, lower 9, cli 4, and fewer elsewhere). They sit in a handful of functions
whose goals' facts name a large `abbrev` spec (the `abbrev mutual` block of `sgs.ms_ua` in types'
`gspecific`, `tx.unesc_one` in eval's `text`), the suspected cause; the follow-ups are #2384 (syntax),
#2396 (types), #2397 (eval) and #2399 (lower). Rattle's side of it, a default tactic that tries
`grind_qf` first with its full budget, is the Rattle note #2400.

**When the budget-outs are few:** a shut copy changes every contract that names the definition. Where
only two or three goals of one function run out, answering each one in `proofs/` with the `grind`
call that proves it (`f-returns known = grind (…)`) is cheaper: a hand answer replaces the default
tactic, so `grind_qf` is never tried. Check with `proof_steps.ts CRATE --fresh` that the steps went.

**When it doesn't work:** the expensive definition is one the downstream proof also has to evaluate.
Then state its cases once ([State each case once](state-each-case-once.md)) and let downstream cite
the lemmas.
