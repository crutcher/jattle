# normalize: Unicode normalization of identifiers, as Julia's

Julia names an identifier by JuliaSyntax's `normalize_identifier`: NFC, with Base's `_julia_charmap`
fold (`ɛ`→`ε`, `µ`→`μ`, `·` `·`→`⋅`, `−`→`-`, `ℏ`→`ħ`). This crate builds that in layers (#73).
- **Done:** the Unicode data NFC needs, generated from Julia's own utf8proc, and the lookups into it
  (#524); NFD and the canonical order (#525); canonical composition, and so NFC (#526).
- **Next:** `symbol_of` (#527), NFC with Julia's fold, which `ast` will use in place of its refusal of
  names normalization could change (#520).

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
| `push_decomp(p, out)` | Appends `p`'s full canonical decomposition (`specs.decomp_of`): a Hangul syllable's by arithmetic, another's from the table, or `p` itself. |
| `settle(c, out)` | Places one more code point in canonical order (`specs.settle`): a starter last, a mark before the trailing marks of a higher class, so each run of marks is a stable sort by class. |
| `nfd(xs)` | The canonical decomposition of code points (`specs.nfd`): each decomposed, then the marks in order. |
| `compose_pair(a, b)` | What `a` then `b` compose to (`specs.compose_pair`): Hangul by arithmetic (L+V, LV+T), or the table's composite. |
| `compose(xs)` | Canonical composition of code points in canonical order (`specs.compose`): each joins the last starter when they compose and nothing between blocks it (the last kept has a lower class, or is the starter). |
| `nfc(xs)` | NFC (`specs.nfc`): `compose` of `nfd`. |

`tools/nfc_tables.jl` writes `src/tables.rt` under the reference Julia. It checks every code point
against Julia's `Base.Unicode.normalize`:
- its NFD is the table's (or, for a Hangul syllable, the arithmetic's);
- each composite's pair composes back to it under NFC.

Each table stays under the 10000 integers that `types` holds, so the specs name the code's own
constants, and the table exists once.

## How it is checked

- **Proofs:** each scan is proved against its spec (`proofs/Steps.antt`, `proofs/Scans.antt`), and each
  lookup is that scan on its table (`proofs/Tables.antt`). `push_decomp`, `settle` and `nfd` are proved
  against their specs (`proofs/Nfd.antt`), and so are `compose_pair` and `compose` (`proofs/Compose.antt`).
  The crate is `#![total]`.
- **Planted bugs**, each refused by the proofs: `class_in` returning a range's `hi` for its class;
  `index_of` off by one; `settle` moving a mark past one of the same class (`>=`), which isn't a stable
  sort; a Hangul syllable's trailing consonant off by one; composing through a mark of the same class
  (`<=` for `<`); the LV+T bound off by one.
- **Tests:** `known_values` checks the lookups on values Julia gives: U+0301's class is 230; `é`
  decomposes to `e` and U+0301 and composes back; `A` and a Hangul syllable aren't in the table.
  `nfd_values` checks NFD on values Julia's `normalize(s, :NFD)` gives: precomposed letters, Hangul
  syllables of two and three jamo, marks reordered by class but not past a starter, and a full
  decomposition (`ǖ`). `nfc_samples` runs NFC over 1567 samples with Julia's own NFC (`src/samples.rt`,
  written by `tools/nfc_tables.jl`): every primary composite from its NFD, Hangul syllables from their
  jamo, and 600 short strings that mix letters, marks of several classes, composites, jamo, and
  starters that compose. It checks the spec too: composing through a mark of the same class, planted
  in both spec and code (so the proofs pass), fails it.
- **The data:** the generator's checks against utf8proc, on every code point.

## Pitfalls

- The tables are Julia's utf8proc's, version 2.12.0 with Julia 1.14.0-rc1. When `tools/reference_julia`
  moves, rerun `tools/nfc_tables.jl`.
