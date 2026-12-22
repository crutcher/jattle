# types_driver_unproved: types built and printed, a line at a time

Builds types from small programs with [`types`](..)' normal forms, and prints them, for the
differential test against Julia ([`tools/difftest.py`](../../../tools/difftest.py) `types`, #561).
The normal forms (`normal::union_of`, `normal::tuple_of`) and the printing (`show::show_type`) are
proved; this driver is unproved because it only reads and writes.

## Running it

```sh
bazel build //crates/types/driver:types_driver_unproved
printf 'normal %s\n' 000111 | bazel-bin/crates/types/driver/types_driver_unproved
```

- **Input:** `normal p` or `idem p`, a program as its bytes in hex. Each byte is:
  - a leaf, 0 to 10: `Int64`, `Int8`, `Float64`, `Bool`, `Nothing`, `Real`, `Integer`, `Signed`,
    `Any`, `Union{}`, `Number`;
  - `16 + n` (n from 1 to 4): the union of the top `n`;
  - `32 + n` (n up to 4): the tuple of the top `n`;
  - `48 + n` (n up to 3): the tuple of the top `n` and a `Vararg` of the one above them.

  An operation without enough operands is skipped.
- **Output:** for `idem`, `same` if normalizing the top union's components again gives it back, else `differs`. For `normal`, the top type as Julia prints it, in hex; `error` where Julia throws ("Tuple field type
  cannot be Union{}"); `empty` for no type.

## How it is checked

- **Unproved:** it only parses the programs and writes the answers. What it prints comes from
  `union_of`, `tuple_of` and `show_type`, each proved to its spec.
- **Against Julia:** `tools/difftest.py types` compares every answer with Julia's. A driver that
  mapped `Real` to `Integer` made 181 of 1,000 cases differ.
