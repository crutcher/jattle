# normalize: Unicode normalization of identifiers, as Julia's

Julia names an identifier by JuliaSyntax's `normalize_identifier`: NFC, with Base's `_julia_charmap`
fold (`ɛ`→`ε`, `µ`→`μ`, `·` `·`→`⋅`, `−`→`-`, `ℏ`→`ħ`). This crate builds that in layers (#73).
- **This layer (#524):** the Unicode data NFC needs, generated from Julia's own utf8proc, and the lookups
  into it.
- **Later layers:** NFD and the canonical order (#525), composition (#526), then `symbol_of` (#527),
  which `ast` will use in place of its refusal of names normalization could change (#520).

**Use it when** a name's characters need their canonical class, decomposition or composition.
**Not for** text in general: it is identifiers' NFC, as Julia's, and nothing more.

## What it offers

| Item | What it gives |
|---|---|
| `tables` (generated) | `CCC`: the combining classes, as `lo, hi, class` ranges. `DECOMP_KEYS`, `DECOMP_START`, `DECOMP_DATA`: each code point NFD changes, but the Hangul syllables (which decompose by arithmetic), and its full NFD. `COMP_FIRST`, `COMP_SECOND`, `COMP_RESULT`: the primary composites, by the pair they compose from. |
| `ccc(p)` | `p`'s canonical combining class (`specs.ccc`). |
| `decomp_index(p)` | Where `p`'s decomposition is in `DECOMP_KEYS`, or past its end (`specs.decomp_index`). |
| `comp_index(a, b)` | Where the composition of `a` then `b` is, or past the end (`specs.comp_index`). |
| `class_in`, `index_of`, `pair_index` | The scans those use, for any table. |

`tools/nfc_tables.jl` writes `src/tables.rt` under the reference Julia. It checks every code point
against Julia's `Base.Unicode.normalize`:
- its NFD is the table's (or, for a Hangul syllable, the arithmetic's);
- each composite's pair composes back to it under NFC.

Each table stays under the 10000 integers that `types` holds, so the specs name the code's own
constants, and the table exists once.

## How it is checked

- **Proofs:** each scan is proved against its spec (`proofs/Steps.antt`, `proofs/Scans.antt`), and each
  lookup is that scan on its table (`proofs/Tables.antt`). The crate is `#![total]`.
- **Planted bugs**, each refused by the proofs: `class_in` returning a range's `hi` for its class;
  `index_of` off by one.
- **Tests:** `known_values` checks the lookups on values Julia gives: U+0301's class is 230; `é`
  decomposes to `e` and U+0301 and composes back; `A` and a Hangul syllable aren't in the table.
- **The data:** the generator's checks against utf8proc, on every code point.

## Pitfalls

- The tables are Julia's utf8proc's, version 2.12.0 with Julia 1.14.0-rc1. When `tools/reference_julia`
  moves, rerun `tools/nfc_tables.jl`.
