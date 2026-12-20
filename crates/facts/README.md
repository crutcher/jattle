# facts: general AnTT facts that Jattle's crates share

Lemmas about ℕ, its bits, and lists, proved once and imported by any crate that needs them. The crate has
no code: its lemmas are in `lemmas/`, which Rattle serves as `Rattle.facts.specs.Lemmas.*`.

**Use it when** a proof needs a fact about numbers, bits or lists that says nothing about your crate's
own types. Search first: `tools/lemmas.py` searches this library together with AnTT's and Rattle's, so a
fact that AnTT already has isn't added here again.

**Not for** facts about one crate's specs (limbs, tokens, trees): those stay in that crate, or in a domain
library built on this one (the limb library, #118). A fact that AnTT's `native` library should have can
start here, and be proposed upstream later.

## Using it

Depend on it in `BUILD.bazel` (`deps = ["//crates/facts", ...]`), and import by module:

```antt
from Rattle.facts.specs.Lemmas.Arith use divides-as, gcd-mod
from Rattle.facts.specs.Lemmas.Bits use count_ones-split
```

Editing a lemma's proof doesn't make the crates that import it prove theirs again: only a changed
statement does.

## Modules

| Module | What it holds |
|---|---|
| `Lists` | Facts about lists. |
| `Arith` | Powers, the greatest common divisor, and division with remainders. |
| `Bits` | Single bits, counting ones, and logic on bits. |

### `Lists`
- `replicate-snoc k x`: `replicate (k + 1) x ≡ replicate k x ++ [ x ]`. One more copy goes at the end.

### `Arith`
- **Powers**
  - `square-pow b m`: `(b * b) ^ m ≡ b ^ (2 * m)`.
  - `pow-halve r b k`: `r * b ^ k ≡ (r * b ^ (k % 2)) * (b * b) ^ (k / 2)`. One step of powering by squaring: the low bit of `k` goes into `r`.
- **The greatest common divisor** (`native.Gcd`'s `gcd`)
  - `gcd-zero a`: `gcd a 0 ≡ a`.
  - `gcd-mod a b`: `gcd a b ≡ gcd b (a % b)`. Euclid's step.
- **Division and remainders**
  - `divides-as n q r d`: from `q * d + r ≡ n` and `r < d`, get `(q ≡ n / d) × (r ≡ n % d)`. A quotient and a remainder below the divisor are the division's.
  - `mod-mixed l w d p`: from `l < w` and `0 < p`, get `(l + w * d) % (w * p) ≡ l + w * (d % p)`. Cutting a number at a weight `w * p` keeps what is below `w`.
  - `mod-low x r b u`: from `b ≤ u`, get `(x + 2 ^ u * r) % 2 ^ b ≡ x % 2 ^ b`. The low bits of a number come from its part below `2 ^ u`.

### `Bits`
- **One bit** (`native.Bits`' `test_bit`)
  - `bit-value n i`: `n / 2 ^ i % 2 ≡ cond (test_bit n i) 1 0`. A bit as a number.
- **Counting ones** (Rattle core's `count_ones width n`, the ones below bit `width`)
  - `count_ones-same w m n`: if `m` and `n` agree on every bit below `w`, `count_ones w m ≡ count_ones w n`.
  - `count_ones-wide w j n`: from `n < 2 ^ w`, get `count_ones (w + j) n ≡ count_ones w n`. There are no ones past a number's width.
  - `count_ones-split u w x r`: from `x < 2 ^ u`, get `count_ones (u + w) (x + 2 ^ u * r) ≡ count_ones u x + count_ones w r`. Ones split at bit `u`.
  - `count_ones-le w n`: `count_ones w n ≤ w`.
- **Logic**
  - `test_bit-and_not m n k`: `test_bit (m - bit_and m n) k ≡ (test_bit m k && not (test_bit n k))`. `m - bit_and m n` keeps the bits of `m` that `n` lacks.

## How it is checked

Every lemma is proved, and the build checks each proof (`bazel build //crates/facts`). A lemma has no code
for tests or mutation runs to exercise, so a mistake shows as a statement too weak to be useful.
Before a lemma lands here, its first user has to use it.

## Pitfalls

- **Two `replicate`s, two `ℕ`s.** `std.List`'s `replicate` counts with `std`'s unary `ℕ`, which isn't
  `Prim.Native.Nat`'s. Write facts against `native.List`, as the crates do.
- **The 64 is a parameter.** `mod-low` and `count_ones-split` take the word width as an argument
  (`mod-low x r b 64 …`), so they serve any width, not only limbs of 64 bits.
