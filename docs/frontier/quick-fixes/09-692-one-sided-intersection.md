# Quick fix 09: state #692's intersection contract one-sided before it meets parametric types

*Issue draft (an edit to #692), not filed. Checked 2026-12-23 against #692's body; the sample counts are from the types report, unchecked. Source: RFC 05. Labels: `area:types`, `proof-debt`.*

## Problem

#692 asks to prove that in a well-formed, declared store, `mem v (intersect a b)` holds exactly when
`mem v a` and `mem v b` do, "where Julia's typeintersect is exact" (its title). It already carves out
`Type{T}` against a kind, where only `⊇` holds. For today's store that is fine.

It won't extend to M9. With parametric types, Julia's `typeintersect` over-approximates more widely: on
20,000 random pairs, 304 (1.5%) results weren't `<:` both arguments by Julia's own `<:`, and 62 changed
when the arguments were swapped (types report). A two-sided contract will keep growing exceptions.

## Fix

Make the contract one-sided, and the exact case a separate lemma: `mem v a ∧ mem v b → mem v
(intersect a b)` always (so "empty" means disjoint, which is what ambiguity detection needs), and
equality only on a named fragment. Add swapped-argument and `i <: a` checks to the difftest.

## Done when

#692 states the one-sided contract as the main claim and the exact case as a fragment lemma.
