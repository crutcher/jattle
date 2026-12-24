# driver_unproved: what the test drivers share

The IO and number text that the differential test's drivers share:
[`nat_driver_unproved`](../drivers/nat), [`bigint_driver_unproved`](../drivers/bigint)
and [`bigfloat_driver_unproved`](../drivers/bigfloat). It reads all of standard input, writes
standard output, splits lines into words, and reads and writes numbers in hex as limbs of 64 bits,
the lowest first. It is unproved because drivers only read and write, and its hex code is unchecked
except through the drivers. #140 would put the drivers' IO in one proved place (and have the lexer's
driver, [`lex_unproved`](../conformance/lexer), use it too, which it doesn't yet); Its round trips are `check` properties in its own tests.

| Function | Does |
|---|---|
| `read_all()` | all of standard input, or `None` if a read fails |
| `write_all(bytes)` | writes all of `bytes` to standard output; false if a write fails or writes nothing |
| `lines(src)` | each line's `(start, end)`, without its `\n`; a last line with no `\n` counts |
| `words(line)` | each word's `(start, end)`, split at spaces (only `' '`, not tabs) |
| `hex_limbs(text)` | the number in hex, as limbs; digits in either case, and any other byte reads as 0 |
| `hex_word(text)` | the lowest limb of `hex_limbs(text)`, or 0 for empty text |
| `hex_text(hex)` | the bytes of a number in hex, the most significant first: how difftest writes a text, `0` for the empty one |
| `put_hex_bytes(out, bytes)` | appends each byte as two lowercase hex digits |
| `put_hex_limbs(out, limbs)` | appends lowercase hex with no leading zeros, and `0` for zero |
| `put_number(out, n)` | appends `n` in decimal |

The evaluators' outcomes are written by [`driver_outcome_unproved`](outcome), a package of its own so
that only the drivers that evaluate depend on `eval` (#1098).

## Running it

It is a library, not run on its own: a driver names `//tests/driver:driver_unproved` in its `deps`
and does `use driver_unproved::{read_all, lines, words, ...}`. To see it work, run a driver (each
one's README says how), or `tools/python/difftest.py CRATE`.

## How it is checked

- **Unproved.** Its tests (`src/tests.rt`, #1189, #130) check `lines`, `words` and the hex functions on
  examples, and the round trips as properties: limbs through `put_hex_limbs` and `hex_limbs`, bytes
  through `put_hex_bytes` and `hex_text`, and a text in Python's form (no leading `0` digit, so maybe
  an odd number) through `hex_text` (500 cases each). The test target is
  `driver_test_unproved`, as an unproved crate's must be.
- **Through the drivers:** every differential test (`tools/python/difftest.py nat`, `bigint`, `bigfloat`)
  sends its operands through `hex_limbs` and its answers through `put_hex_limbs`, and compares them
  with Julia's. A bug here shows as a difference in every crate at once.

## Pitfalls

- **`hex_word` drops all but the lowest limb, and `hex_limbs` reads a stray byte as 0,** with no
  error: a malformed operand gives a wrong number, not a failure.
