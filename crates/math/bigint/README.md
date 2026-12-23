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
| `is_zero` | `eqb_ℤ self (pos 0)` |
| `divide(d, how)` | `(quotient_by how self d, remainder_by how self d)`, for `how` one of `Truncate`, `Floor` or `Ceiling`, and `d` not 0 |
| `div`, `rem` | Julia's `div` and `rem`: `self /ℤ d` (truncated), and what is left, with `self`'s sign |
| `fld`, `modulo` | Julia's `fld` and `mod`: the quotient rounded down, and what is left, with `d`'s sign |
| `cld` | Julia's `cld`: the quotient rounded up |
| `pow(e)` | `power self e` (core's), so negative just when `self` is and `e` is odd |
| `gcd` | `pos (gcd (magnitude self) (magnitude other))`, never negative, as Julia's `gcd` |
| `shl(k)`, `shr(k)` | `self *ℤ pos (2 ^ k)`, and `floor_div self (2 ^ k)`: Julia's `<<` and `>>`, which shifts in copies of the sign bit |
| `and`, `or`, `xor`, `not` | `specs.int_and` and the rest: Julia's `&`, `|`, `⊻` and `~` on two's complement, where `-(n + 1)` has the bits of `n` flipped and ones above without end. Each is a `Nat` operation on the magnitudes, chosen by the signs. `proofs/Bits.antt` proves that each acts on every bit (`specs.int_bit`) as its name says. |
| `from_i64`, `from_u64`, `from_i128`, `from_u128` | The integer itself (`pos x` for the unsigned ones) |
| `to_i64`, `to_i128` | `specs.within lo hi self`: `Some self` if it fits the type, and `None` where Julia's `Int64(x)` would throw |
| `to_u64`, `to_u128` | `specs.unsigned_within hi self`: `Some n` for `pos n` below `hi`, and `None` for a negative or larger integer |
| `to_text(base)` | Julia's `string(x; base)`, bases 2 to 62: a `-` for a negative integer, then `Nat::to_text`'s digits. Its contract is that reading it back gives `self` (`specs.read_signed base result ≡ Some self`). |
| `from_text(text, base)` | `specs.read_signed base text`: what Julia's `parse(BigInt, text; base)` reads, a `-` or `+` or neither, then one digit or more; `None` for anything else |
| `to_f64` | `of_int binary64 self` (RattleIeee): Julia's `Float64(x)`, nearest with ties to even, and `±Inf` past the largest float. Built by `Nat::to_f64_bits` on the magnitude. |
| `trunc_f64(x)` | `specs.truncated x`: Julia's `trunc(BigInt, x)`, the float's value rounded toward zero, or `None` for an infinity or a NaN, where Julia throws. Read from the bit pattern's fields; `proofs/Floats.antt` proves each kind of pattern (normal, subnormal, special) against RattleIeee's `of_bits`. |
| `floor_f64(x)`, `ceil_f64(x)` | `specs.floored x`, `specs.ceiled x`: Julia's `floor(BigInt, x)` and `ceil(BigInt, x)`, the truncation stepped by one when the value has a fraction (`specs.fractional`) on that side |
| `from_f64(x)` | `specs.exact_int x`: Julia's `BigInt(x)`, the value if it is whole, and `None` where Julia throws `InexactError` |
| `round_f64(x)` | `specs.nearest_int x`: Julia's `round(BigInt, x)`, to the nearest integer with a tie to the even one (`nat`'s `round_up NearestEven` on the value's quotient and remainder) |

## Representation

`BigInt { negative, magnitude }`, with the invariant that zero is never negative, so each integer has
just one sign and magnitude. The model is `specs.signed negative magnitude`, which is `pos magnitude`
or `neg_ℤ (pos magnitude)`.

## How it is checked

- **Proofs:** every contract is proved, and the build checks each one.
- **Mutation testing:** `tools/python/mutants.py bigint --all` kills every mutant.
- **Julia:** `tools/python/difftest.py bigint`, with signed operands biased to limb edges, compares each operation with Julia's `BigInt`.
- **Laws:** `crates/math/bigint/laws` states them as `check` properties with `expect` matchers on the integers themselves. `BigInt` has `PartialEq` and `Show`, in decimal, so a failure shows both values.

## Pitfalls

- **`from_text` reads `Int`'s grammar, not all of what Julia's `parse(BigInt, …)` takes.** Julia's also reads a
  second sign and spaces, through GMP (`"--5"` is 5, and `"- -5"` too), which `Int`'s rejects. That looks like a
  bug in Julia (#189).
- **Division by zero is a precondition,** not an error value: Julia throws `DivideError` there, and the interpreter checks before it calls. `divrem` of `Nat` underneath rounds toward zero; `divide` steps the quotient's magnitude by one, and takes the remainder `|d| - r` to the other side, when the rounding is away from zero.

- **`from_negated_nat(0)` is zero, not negative.** The invariant keeps zero's sign positive, and every constructor goes through it.
- **`less` and `equal` stay beside the traits:** their contracts are `ltb_ℤ` and `eqb_ℤ`, which proofs about integers use directly; the traits' are `int_cmp`'s, for generic code and `<`, `==`.
