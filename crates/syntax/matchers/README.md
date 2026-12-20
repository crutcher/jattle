# syntax_matchers: matchers for the syntax crate's tests

`syntax_matchers` is [`expect`](../../expect/README.md) for `syntax`'s values. It lexes source into tokens with their text (`Piece`), and matches them by kind and text, so a lexer test reads as the tokens it expects and a failure shows the source it came from. The lexer's unit tests live here, and the lexer's conformance test (`tests/conformance/lexer`) reports through it. Tree matchers are next (#54).

**Use it when** a test checks what the lexer (or, later, the parser) makes of some source.

**Not for:** proving the lexer. Its contracts (`syntax::lexer::tokenize` ensures `spec.lex`) do that; these tests check readable cases and give readable failures.

## A test

```rattle
use expect::{expect_that, Recorder};
use syntax::token::Kind;
use syntax_matchers::{lex, tok, tokens_are};

#[test]
#[partial]
fn lexes_an_expression() -> u8
    requires io { [] ≡ io.old }
    always io { ⊤ }
{
    let mut r = Recorder::new();
    expect_that!(&mut r, lex(b"a + 1"), tokens_are![
        tok(Kind::Identifier, b"a"), tok(Kind::Whitespace, b" "), tok(Kind::Plus, b"+"),
        tok(Kind::Whitespace, b" "), tok(Kind::Integer, b"1"),
    ]);
    r.finish()
}
```

A failure shows each token as its kind, its text and where it starts:

```
  Expected: has 3 elements, which in order [0] is Identifier, and has field text that is equal to b"a", [1] is Plus, ...
    Actual: [Identifier "a" at 0, Minus "-" at 1, Integer "1" at 2],
      whose element [1] is Minus "-" at 1, which isn't Plus
```

## What it has

| Item | What it is |
|---|---|
| `lex(src)` | The tokens of `src` as `Piece`s: kind, `code` and `point`, start, and text. |
| `tok(k, t)` | Matches a piece of kind `k` with text `t`: `all_of![kind_is(k), text_is(t)]`. |
| `kind_is(k)` | Matches a piece of kind `k`, by `syntax::kinds::code` and `point`. Its spec is `eqb` of those numbers. |
| `text_is(t)` | Matches a piece whose text is `t` (`field(TextOf, eq(..))`). |
| `tokens_are![..]` | `expect`'s `elements_are!`, over pieces. |
| `names::names(k)` | A kind's name in Jattle and in Julia, or `None` for an operator outside ASCII. |

## Modules

| Module | What it has |
|---|---|
| `lib.rt` | `Piece`, `lex`, the matchers, and `Show` for pieces. |
| `names` | Kind names, written by `names.py` from `crates/syntax/src/token.rt`. Run it when `Kind` changes; the `match` is exhaustive, so the build fails until it runs. |
| `tests.rt` | The lexer's unit tests, and the matchers' own. |

## How it is tested

The lexer's tests are this crate's tests. The matchers are proved (each `matches` returns its spec) and tested on their own (`kinds_match_by_their_numbers`, `a_token_failure_shows_the_tokens`). Planted bugs in `kind_is` and `TextOf` fail the build, and one in `lex` fails the lexer's tests.

The conformance test runs `tests/conformance/lexer/check`, an unproved binary over this crate, on each corpus file. A difference prints as an `expect_that!` failure, with the file, the token and the byte where the lists part.

## Pitfalls

- **`Kind` has no `PartialEq`,** so compare kinds with `kind_is`, not `eq`. Deriving one would cost `syntax` a proof that grows with the square of its 127 kinds.
- **Import `expect`'s macros by name** (`use expect::{expect_that, verify_that};`). A macro of another crate isn't in scope otherwise.
- **The tests print,** so each is `#[partial]` with `requires io { [] ≡ io.old }` and `always io { ⊤ }`.
