# utf8: characters decoded from UTF-8 as Julia decodes them

`decode(c, rest)` reads the character that starts with byte `c`: how many bytes it takes, whether they
are valid UTF-8, and its code point. A lead byte takes up to as many continuation bytes as its form
asks for and stops at the first that isn't one, so an overlong form or a surrogate is one invalid
character of all its bytes: Julia's `read(::IO, Char)`, which `iterate(::String)` agrees with.
`valid_text` asks it of every character. It came out of `lexer` (#778) so that `normalize` (util) and
`lexer` (verne) share it, and it is util's, not generic: invalid bytes are grouped as Julia groups
them.

**Use it when** you walk a text by characters as Julia does: lexing, normalizing identifiers,
counting columns.

**Not for** a character's classes or widths: those are Julia's Unicode tables, in `lexer`
(`unicode`, `widths`).

| Item | What it is |
|---|---|
| `Decoded` | A character: `width` (1 to 4 bytes), `valid`, and `point`. |
| `decode(c, rest)` | `specs.decode c rest`, with its helpers `is_continuation`, `wanted`, `lead_bits`, `continuations`, `accumulate`, `least`, `is_scalar`. |
| `valid_text(text)` | `specs.valid_text text`: every character valid. |

[`specs/Lib.antt`](specs/Lib.antt) has them and the folds over a text's characters that other crates
state their specs with: `all_from` (a property of each, as `valid_text`), `sum_chars` (a sum, as
`lexer`'s `text_width`) and `concat_chars` (a concatenation, as `cli`'s `indent`). Each is an instance
of one walk, `fold_from`. [`lemmas/Utf8.antt`](lemmas/Utf8.antt) exports the walk's step
(`fold_from-step`, which a new fold's step is an instance of), those of the instances
(`valid_text-step`, `sum_chars-step`, `concat_chars-step`), `decode-width` and the rest as
`Rattle.utf8.specs.Lemmas.Utf8`.

## How it is checked

- **Tests** (`src/tests.rt`, #1189): each width of character (ASCII, `é`, `€`, an emoji), each way one
  is invalid (a lone continuation, a byte no form starts with, an overlong form, a surrogate, a
  character cut short), `valid_text`, and the parts (`wanted`, `least`, `is_scalar`). All 24 claims are
  proved at build (`prove_that!`, #1718), from the contracts on the known bytes; `first!` is a macro, not a
  function, so that a proof sees `decode`'s contract through it.
- **Proofs:** every function is proved equal to its spec when the crate is built
  (`bazel build //crates/util/utf8`); the loops of `continuations`, `accumulate` and `valid_text` by
  their invariants (`proofs/Invariants.antt`) and `proofs/Lib.antt`'s answers. `tools/shell/spec_check.sh`
  checks the specs with AnTT alone.
- **Against Julia:** `bun tools/typescript/src/spec_lex.ts --utf8` compares `decode` with Julia's on random bytes,
  by hand; the lexer's conformance corpus exercises it on every file.

## Pitfalls

- **A decoded character is at least one byte** (`decode-width`): a loop over a text advances by
  `width`, never by one.
