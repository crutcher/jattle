# facts: proof ledger

What `facts` claims, and how each claim stands (#369; the format is `tools/typescript/src/proof_ledger.ts`'s).

| Id | Claim | Status | Rests on |
|---|---|---|---|
| `facts.bits` | a bit of a number is its value's digit, and counts of ones add and split | proved: `bit-value` | |
| `facts.count_ones` | the ones of a wider window count those of the narrower | proved: `count_ones-wide` | |
| `facts.state-laws` | the state-with-short-circuit monad meets the monad laws, pointwise (`left-id`, `right-id`, `assoc`) | proved: `assoc` | |
| `facts.state-keeps` | an action built from `ret`, `throw`, `bind` and `each` keeps any reflexive, transitive relation between start and end states that its parts keep | proved: `keeps-each` | |
| `facts.triples` | `Triple`, `TripleE` and `PTriple` are `HTriple` at a shape of postcondition, and each of their rules is an `ht-` rule (`ht-ret`, `ht-throw`, `ht-conseq`, `ht-bind`, `ht-or-pre`, `ht-carry`, `ht-each`) through `ht-conseq`: `triple-each`, `triplee-each` and `ptriple-each` are `ht-each` (#1394) | proved: `ht-each` | `facts.state-keeps` |
| `facts.plain-state-keeps` | an action of the state monad without failure, built from `pure`, `gets`, `modify`, `bind`, `mapM`, `mapM_` and `foldM`, keeps any reflexive, transitive relation between start and end states that its parts keep | proved: `keeps-pst-foldM` | |
| `facts.order` | a total order gives the laws of `PartialEq`, `Eq` and `PartialOrd`, and `Ord`'s two `matches` facts, for the `eq` and `partial_cmp` read off it, or for any that agree with it at every pair | proved: `ord_laws-matching` | |
| `facts.fuel-stable` | a fuelled recursion whose step reads only handles below its own gives one answer at any fuel above the handle, and two whose steps agree give the same | proved: `fuel-stable` | |
| `facts.marks` | every function ends and never panics, but those that state an exemption with its reason (`#[partial]` for a printer or a test, `panics_only_if` for an abort by design); a caller's proof uses both | proved: `marks` | |
