# Quick fixes: issue drafts

Thirteen small fixes the research turned up, and two more the reviews found (14 and 15). None needs an
RFC decision. Each draft is written as the issue (or the edit to an existing issue) it would become. The
reviews' corrections are applied in the drafts, and their evidence was rechecked on 2026-12-23 against
`main` at `4b500b9` (the issues they edit, the same day) and, where Julia is involved, Julia
1.14.0-rc1. Nothing here is filed: the maintainer decides.

| # | Draft | Kind | Source |
|---|---|---|---|
| 01 | [SPEC.md says lowering has no semantic theorem](01-spec-lowering-theorem.md) | doc fix | RFC 04, corrected by its review |
| 02 | [`stack.lowering` should say what its theorems cover](02-proofs-ledger-stack-lowering.md) | doc fix, ledger `open:` row, new `proof-debt` issue | RFC 04, corrected by its review |
| 03 | [Rewrite #793: float powers are Julia code](03-793-float-powers.md) | edit #793 | RFC 08, with its review's additions |
| 04 | [#664's text no longer matches the code](04-664-fuel-text.md) | edit #664 | RFC 10, corrected by its review |
| 05 | [A 100,000-iteration loop runs out of fuel](05-loop-out-of-fuel.md) | bug | RFC 10, corrected by its review |
| 06 | [`base_name` checks type names before builtins](06-base-name-lookup-order.md) | performance | RFC 10, corrected by its review |
| 07 | [Build `verne` with `o3 = True`](07-verne-binary-o3.md) | build | RFC 10, corrected by its review |
| 08 | [#101: julia-sub is a starting fragment](08-101-julia-sub-wording.md) | edit #101 | RFC 05, with its review's addition |
| 09 | [#692: a one-sided intersection contract](09-692-one-sided-intersection.md) | edit #692 | RFC 05 |
| 10 | [#773: compare up to renaming of world numbers](10-773-world-renaming.md) | harness | RFC 08 |
| 11 | [`2>&1` prints all stdout before stderr](11-stream-interleaving.md) | bug | RFC 02 |
| 12 | [A failed write exits 1 silently](12-failed-write-silent.md) | bug | foreign report |
| 13 | [Move `lower-refines` into a `lemmas/` directory](13-export-lower-refines.md) | proof layout, with #795's split | RFC 11, corrected by RFC 04's and RFC 11's reviews |
| 14 | [Dispatch rescans the whole type store per method](14-dispatch-rescans-type-store.md) | performance | RFC 10's review |
| 15 | [Labelled `break` and `continue` run as plain ones](15-labelled-jumps-ignored.md) | bug | RFC 11's review |

What the reviews changed: 01 and 02 no longer say `lower-refines` covers every form but definitions. It
covers linearizing, for the statements a program runs before its first definition. 03 adds that rc1
leaves `pow_body`'s final `muladd` unfused. 04 adds the choice of the fuel's shape. 05 gives the measured
caps (66,666 iterations for its loop). 06 tests `fn_op` first, since `Int64`, `Float64` and `Bool` are
both builtin and type names. 07 gives the measured 1.8–2.0×. 08 adds nominal inheritance. 13 is now a
move of the proof, about 5,700 lines, since `lemmas/` can't import `proofs/`.

The first recheck changed two of them. Quick fix 12: Julia does not always print an `IOError` on a failed
write. To a full file it exits 0 with a finalizer error; only on a broken pipe does it print the
`IOError` and exit 1. Quick fix 02: the comment beside the five `⊥` cases points at #656, which is
closed, so nothing open tracks them. The recheck at `4b500b9` changed less: 06 counts 36 builtin type
declarations, not 35; 15 named a `fidelity` label, which doesn't exist; and 08 no longer says julia-sub
is decidable because of what it leaves out. The other claims still hold, with line numbers updated where
code moved.
