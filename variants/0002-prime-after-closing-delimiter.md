# Case 0002: a `'` after a closing quote opens a character, and swallows the code after it

- **Issue:** #47 (`upstream-julia`)
- **Julia:** 1.13.5, `Base.JuliaSyntax.Tokenize.lex_prime`
- **Applies to:** the lexer's spec, `crates/verne/lexer/specs/Lex.antt` (`after_value`)
- **Decided by:** the maintainer, 2026-12-19 ("fix it", on #47)

## The bug

A `'` directly after a string or command literal opens a character literal, which then takes
everything up to the next `'`, across lines. The parser reads the result as the adjoint of the string
juxtaposed with an identifier made of the swallowed text, with no error or warning:

```julia
julia> Meta.parseall("\"s\"'\nx = 1\n")          # JuliaSyntax, the default
:($(Expr(:toplevel, :(#= none:1 =#), :("s"' * var"
x = 1
"))))

julia> Base.JuliaSyntax.enable_in_core!(false)  # Julia's older flisp parser
julia> Meta.parseall("\"s\"'\nx = 1\n")
:($(Expr(:toplevel, :(#= none:1 =#), :("s"'), :(#= none:2 =#), :(x = 1))))
```

The same happens after `"""…"""`, a raw string such as `r"a"`, and a command (`` `c` ``,
```` ```c``` ````). After `("s")'` it doesn't, since the token before the `'` is then `)`.

## Why it qualifies

1. **Shown:** the reproduction above, and the cause in the source. After a literal closes, the
   lexer's last token is the closing delimiter (`K"\""`, ``K"`"``, and the triple forms).
   `lex_prime` counts `)`, `]`, `}`, `'`, `end`, names and every literal kind as ending a value, but
   not those delimiters, so the `'` starts a character.
2. **Recorded:** #47.
3. **Obvious fix:** Julia's older parser reads `"s"'` as the adjoint of `"s"`, as `("s")'` and `x'`
   are read today. A string is a value like any other literal, and nothing else in Julia makes code
   silently disappear into an identifier.

## What Verne does

The spec's `after_value` counts `"`, `"""`, `` ` `` and ```` ``` ```` as ending a value, so a `'`
after them is the adjoint operator. In code, such a delimiter is always a closing one: an opening
delimiter is followed by the literal's text, which the lexer reads in the literal's mode.

- `tests/conformance/fixed/prime_after_closer.jl` holds the cases, with tokens written by hand;
  `regenerate.sh` says when Julia starts to agree with them.
- `tools/typescript/src/spec_lex.ts` sets aside any random text where Julia's tokens have a `'` right after a
  closing delimiter, reports how many, and checks that the tokens agree up to that `'` and that
  Verne reads it as the adjoint operator.
