# Case 0003: a `'` after a suffixed adjoint opens a character, and swallows the code after it

- **Issue:** #370 (`upstream-julia`)
- **Julia:** 1.14.0-rc1, `Base.JuliaSyntax.Tokenize.lex_prime`
- **Applies to:** the lexer's spec, `crates/verne/lexer/specs/Lex.antt` (`after_value`)
- **Decided by:** case 0002's decision (the maintainer, 2026-12-19, "fix it", on #47): this is the
  same bug, which 1.14 brought back for another token (#366)

## The bug

In 1.14 a suffixed adjoint such as `'ᵀ` is an `Operator` token, and `lex_prime` doesn't count an
`Operator` as ending a value. A `'` right after it opens a character literal, which takes
everything up to the next `'`, across lines:

```julia
julia> Meta.parse("y = x'ᵀ' + 1"; raise=false)
:(y = (x'ᵀ)' * var" + 1")
```

Julia 1.13.5 read the same text as `(x'ᵀ)' + 1`: its suffixed `'` kept the kind `'`, which ends a
value.

## Why it qualifies

1. **Shown:** the reproduction above, the change from 1.13.5, and the cause in the source.
2. **Recorded:** #370.
3. **Obvious fix:** `x'ᵀ'` is the adjoint of `x'ᵀ`, as `x''` is the adjoint of `x'`; nothing else in
   Julia makes code silently disappear into a character.

## What Verne does

The lexer's `after_value` counts an adjoint, suffixed or not, as ending a value (as it did under
1.13.5), so the `'` after it is the adjoint operator.

- `tests/conformance/fixed/prime_after_suffixed_prime.jl` holds the cases, with tokens written by
  hand; `regenerate.sh` says when Julia starts to agree with them.
