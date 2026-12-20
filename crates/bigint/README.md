# bigint: integers of any size

`BigInt` is Julia's `BigInt`: a signed integer of any size, as a sign and a [`Nat`](../nat) magnitude.
Its model is `ℤ` as Rattle's own integer contracts have it (`RattleIntegers.Integer`: `pos`, `neg_ℤ`,
`+ℤ`, `ltb_ℤ`), so its contracts compose with those of `i64` and the other fixed-width integers. Each
operation's contract is the mathematical function.

**Use it when** you need Julia's `BigInt`, or exact integer arithmetic past `i128`.

**Not for** naturals, where [`Nat`](../nat) has more operations and no sign to keep, or for limbs: a
`BigInt`'s magnitude is a `Nat`, so it is built on `Nat`'s contracts, and its proofs never see limbs.

## The surface so far

| Operation | Contract (on the models) |
|---|---|
| `zero()`, `from_nat(n)`, `from_negated_nat(n)` | `pos 0`, `pos n`, `neg_ℤ (pos n)` |
| `clone`, `is_negative`, `magnitude` | `self`, `ltb_ℤ self (pos 0)`, `magnitude self` |
| `negate` | `neg_ℤ self` |
| `less`, `equal` | `ltb_ℤ self other`, `eqb_ℤ self other` |
| `PartialEq`, `Eq`, `PartialOrd`, `Ord` | ℤ's order (`int_cmp`), with the traits' laws proved from core's `int_total` |
| `add`, `sub`, `mul` | `self +ℤ other`, `self -ℤ other`, `self *ℤ other` |

The rest of the survey in docs/design/numbers.md is to come: Julia's three divisions (`div`, `fld`,
`cld`) and their remainders, `pow`, `gcd`, shifts, two's-complement bit operations, conversions to
and from the fixed-width integers and `Float64`, and text in bases 2 to 62.

## Representation

`BigInt { negative, magnitude }`, with the invariant that zero is never negative, so each integer has
just one sign and magnitude. The model is `specs.signed negative magnitude`, which is `pos magnitude`
or `neg_ℤ (pos magnitude)`.

## How it is checked

- **Proofs:** every contract is proved, and the build checks each one.
- **Mutation testing:** `tools/mutants.py //crates/bigint:bigint crates/bigint/src/lib.rt --all` kills every mutant.
- **Julia:** `tools/difftest.py bigint`, with signed operands biased to limb edges, compares each operation with Julia's `BigInt`.
- **Laws:** `crates/bigint/laws` states them as `check` properties with `expect` matchers, comparing integers by their canonical text, so a failure shows both values.

## Pitfalls

- **`from_negated_nat(0)` is zero, not negative.** The invariant keeps zero's sign positive, and every constructor goes through it.
- **No `Show` yet** (#168), so a matcher can't take a `BigInt` directly. The laws compare canonical text instead.
- **`less` and `equal` stay beside the traits:** their contracts are `ltb_ℤ` and `eqb_ℤ`, which proofs about integers use directly; the traits' are `int_cmp`'s, for generic code and `<`, `==`.
