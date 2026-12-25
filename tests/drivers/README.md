# drivers: the math crates' differential-test drivers

Each driver runs a math crate's operations on lines of standard input, for
[`tools/typescript/src/difftest.ts`](../../tools/typescript/src/difftest.ts), which compares their answers with
Julia's: [nat](nat), [bigint](bigint) and [bigfloat](bigfloat). And [unicode](unicode), for
`util/unicode`'s functions, which `tools/shell/unicode_check.sh` also compares on every code point. They moved here from the crates
(#778) because Julia is their oracle, and the math group holds no Julia specifics; they share
[`tests/driver`](../driver)'s reading and writing. The Verne crates' drivers stay in their crates.
