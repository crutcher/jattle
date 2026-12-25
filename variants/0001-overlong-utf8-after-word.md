# Case 0001: the lexer throws on a word followed by an overlong UTF-8 encoding

- **Issue:** #45 (`upstream-julia`)
- **Julia:** 1.13.5, `Base.JuliaSyntax.Tokenize.lex_identifier`
- **Applies to:** the lexer's spec, `crates/verne/lexer/specs/Lex.antt` (#40)
- **Status:** closed. Julia 1.14, the reference since #366, gives `ErrorInvalidUTF8` here, as Verne does,
  so there is no difference left to keep.

## The bug

Tokenizing a word that is followed directly by an overlong UTF-8 encoding throws
`Base.InvalidCharError`, where any other invalid character gives an `ErrorInvalidUTF8` token:

```julia
julia> collect(Base.JuliaSyntax.Tokenize.tokenize("x\xc0\x80"))
ERROR: InvalidCharError{Char}('\xc0\x80')
```

It happens after any word (an identifier, `true`, a macro's name, a word that ends outside ASCII)
and for every overlong form (`C0 80`, `C1 BF`, `E0 80 80`). In the same place, stray continuation
bytes, truncated sequences, `F8`, encoded surrogates and code points past U+10FFFF all lex as
`ErrorInvalidUTF8`.

## Why it qualifies

1. **Shown:** the reproduction above, and the cause in the source. `lex_identifier` passes the next
   character to `Unicode.isgraphemebreak!` without checking that it is valid, and that converts it
   with `UInt32(c)`, which throws for an overlong `Char`. Malformed characters take another path and
   never reach it.
2. **Recorded:** #45.
3. **Obvious fix:** Julia's lexer gives `ErrorInvalidUTF8` for an invalid character everywhere else,
   including after a word. A lexer that never throws is plainly what was meant.
4. **Formalization:** the spec's `lex` is a total function from bytes to tokens, and its theorems
   (lossless, no empty token) say so for every input. Copying the bug would mean a result of "no
   tokens: Julia threw" for these inputs alone.

## What Verne does

The word ends where Julia's would, and the overlong character is a token `ErrorInvalidUTF8` of its
whole width. `tools/typescript/src/spec_lex.ts` sets aside any random text on which Julia's lexer throws, and
reports how many it set aside.
