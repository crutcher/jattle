# drivers: the math crates' differential-test drivers

Each driver runs a math crate's operations on lines of standard input, for
[`tools/python/difftest.py`](../../tools/python/difftest.py), which compares their answers with
Julia's: [nat](nat), [bigint](bigint) and [bigfloat](bigfloat). They moved here from the crates
(#778) because Julia is their oracle, and the math group holds no Julia specifics; they share
[`tests/driver`](../driver)'s reading and writing. The Verne crates' drivers stay in their crates.
