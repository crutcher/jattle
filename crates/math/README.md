# math: exact arithmetic

Numbers of any size, each with its mathematical model: `Nat` as ℕ, `BigInt` as ℤ, `BigFloat` as
MPFR's arbitrary-precision floats. The group's rule (#770): no Julia or Verne specifics, and no
dependency on a later group (util, verne); `rattle/` it may use. `tools/typescript/src/group_check.ts` checks
both, and the breaks still listed in `tools/typescript/src/group_check_exceptions.txt` name the layer of #778
that removes each; none is left (#778).

| Crate | What it gives |
|---|---|
| [nat](nat) | Naturals of any size, proved: arithmetic, bits, division, powers, roots, gcd, and text in a base. The magnitude under `BigInt` and `BigFloat`. Its proof libraries, `proofs/`: Lemmas about limb lists (`Limbs`), limbs as bits (`Bits`), digits (`Digits`) and rounding (`Round`). They stay here until a second crate works on limbs (#118). Its lemmas, `lemmas/`: What other crates import from `nat`: widths (`Widths`) and IEEE's rounding of an integer and its float patterns (`Ieee`). Exported as `Rattle.nat.specs.Lemmas.*`. |
| [nat_testing](nat/testing) | Generators for tests of `Nat` and the crates on it: `nats()` (the same mix as difftest's `gen_nat`) and `shifts()` (at most 400), as `check::Gen`s. difftest's tests check that the two mixes match. `laws`: `Nat`'s laws as `check` properties, which `nat/laws` tests and `nat_fuzz` fuzzes. |
| [nat_bench](nat/bench) | A program that times `Nat`'s operations by size, with [`bench`](../rattle/bench): what a faster algorithm (#122) is compared by. |
| [bigfloat_bench](bigfloat/bench) | A program that times `BigFloat`'s `exp`, `log` and `const_log2` by precision, with [`bench`](../rattle/bench): what a faster series or division (#2152) is compared by. |
| [nat_fuzz](nat/fuzz) | A binary: `Nat`'s laws, run for as long as it is given ([`fuzz`](../rattle/fuzz)). |
| [bigint](bigint) | Integers of any size: a sign and a `Nat`, with `ℤ` contracts that compose with Rattle's fixed-width integers. Arithmetic and comparison so far. |
| [bigint_testing](bigint/testing) | For tests of `BigInt`: `ints()`, a sign and a magnitude from `nats()`, as a `check::Gen`, and `laws`: `BigInt`'s laws as `check` properties, which `bigint/laws` tests and `bigint_fuzz` fuzzes. |
| [bigint_fuzz](bigint/fuzz) | A binary: `BigInt`'s laws, run for as long as it is given ([`fuzz`](../rattle/fuzz)). |
| [bigfloat](bigfloat) | Arbitrary-precision binary floats with MPFR's semantics: a precision per value, MPFR's five rounding modes, signed zeros, infinities and NaN, MPFR's exponent range; every result the exact value rounded (`specs.round_exact`). |
