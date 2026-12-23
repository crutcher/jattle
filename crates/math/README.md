# math: exact arithmetic

Numbers of any size, each with its mathematical model: `Nat` as ℕ, `BigInt` as ℤ, `BigFloat` as
MPFR's arbitrary-precision floats. The group's rule (#770): no Julia or Verne specifics, and no
dependency on a later group (util, verne); `rattle/` it may use. `tools/python/group_check.py` checks
both, and the breaks still listed in `tools/python/group_check_exceptions.txt` name the layer of #778
that removes each: today, the Julia text rules and division names these crates still carry.

| Crate | What it is |
|---|---|
| [nat](nat) | Natural numbers of any size, modelled as ℕ. Its text in a base follows Julia's `parse` and `string`, which are to move to util (#770). |
| [bigint](bigint) | Integers of any size, modelled as ℤ. Its divisions carry Julia's names (`div`, `fld`, `cld`), and its text Julia's `parse(BigInt, …)` rules, both to move out (#770). |
| [bigfloat](bigfloat) | MPFR's arbitrary-precision floats. Its `src/text.rt`, Julia's `tryparse(BigFloat, …)`, is to move to util (#770). |
