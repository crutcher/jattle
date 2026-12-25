# driver: proof ledger

What `driver`, the test drivers' shared IO, number text and answers, claims, and how each claim stands (#369). It is a library under `tests/` that keeps a ledger, so `tools/typescript/src/proof_ledger.ts` reads it as a crate's (#1096).

| Id | Claim | Status | Rests on |
|---|---|---|---|
| `driver.marks` | every function ends and never panics, but those that state an exemption: `read_all` and `write_all` (partial, the host's IO), and `hex_nat`, `hex_word` and `hex_text`, which panic only on an operand that isn't hex | proved: `marks` | |
| `driver.write_all` | a true answer means all of `bytes` was written to standard output | proved: `write_all` | |
| `driver.hex_nat` | `hex_nat(text)` is the number that `text` reads as in hex, and it panics only if `text` reads as none | proved: `hex_nat` | |
| `driver.low_word` | `low_word(n)` is `n` mod 2^64 | proved: `low_word` | |
| `driver.hex_word` | `hex_word(text)` is the number that `text` reads as in hex, mod 2^64, and it panics only if `text` reads as none | proved: `hex_word` | |
| `driver.hex_text` | `hex_text(hex)` is the bytes, most significant first, whose base-256 value is what `hex` reads as, with no leading zero byte | proved: `hex_text` | |
| `driver.put_nat` | `put_nat` appends a text that reads back in hex as `n` | proved: `put_nat` | |
| `driver.put_word` | `put_word` appends a text that reads back in hex as `w` | proved: `put_word` | |
| `driver.put_number` | `put_number` appends a text that reads back in decimal as `n` | proved: `put_number` | |
| `driver.is` | `answers::is(op, name)` is `same_bytes op name`, the spec's `is` | proved: `is` | |
| `driver.flag` | `answers::flag(b)` is `1` for true and `0` for false, the spec's `Flag` | proved: `flag` | |
| `driver.hex` | `answers::hex(n)` reads back in hex as `n`, the spec's `Hex` | proved: `hex` | |
| `driver.word` | `answers::word(w)` is the bytes of `w` | proved: `word` | |
| `driver.tests` | reading and writing hex, lines and words, and the answers agree with hand-written cases | checked: `lines_and_words`, `hex`, `answers` | |
