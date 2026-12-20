# syntax_matchers: matchers for the syntax crate's tests

`syntax_matchers` is [`expect`](../../expect/README.md) for `lexer`'s and `syntax`'s values. It lexes source into tokens with their text (`Piece`), and matches them by kind and text, so a lexer test reads as the tokens it expects and a failure shows the source it came from. It parses source into a green tree, written as Julia's own parser writes it (`tests/conformance/tools/green.jl`), and matches that against Julia's tree, showing the smallest subtree that differs. The lexer's and the parser's unit tests live here, and both conformance tests (`tests/conformance/lexer`, `tests/conformance/parser`) report through it.

**Use it when** a test checks what the lexer or the parser makes of some source.

**Not for** proving the lexer or the parser. Their contracts (`tokenize` ensures `spec.lex`, `parse_all` its spec) do that; these tests check readable cases against Julia and give readable failures.

## A test

```rattle
use expect::{expect_that, Recorder};
use lexer::token::Kind;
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

A parser test writes the tree that Julia gives (run `julia tests/conformance/tools/green.jl FILE` to get it):

```rattle
expect_that!(&mut r, green_of(b"a + 1"), tree_is(green_text(b"
toplevel\t5\t1
  call-i\t5\t5
    Identifier\t1
    Whitespace-t\t1
    Identifier\t1
    Whitespace-t\t1
    Integer\t1
")));
```

and a failure shows the subtree of the first line that differs, on each side:

```
      which differs at line 1, in the subtree
          call-i	5	5
            Identifier	1
            ...
      where the expected tree has
          call	5	5
            ...
```

## What it has

| Item | What it is |
|---|---|
| `lex(src)` | The tokens of `src` as `Piece`s: kind, `code` and `point`, start, and text. |
| `tok(k, t)` | Matches a piece of kind `k` with text `t`: `all_of![kind_is(k), text_is(t)]`. |
| `kind_is(k)` | Matches a piece of kind `k`, by `lexer::kinds::code` and `point`. Its spec is `eqb` of those numbers. |
| `text_is(t)` | Matches a piece whose text is `t` (`field(TextOf, eq(..))`). |
| `tokens_are![..]` | `expect`'s `elements_are!`, over pieces. |
| `tree::parse(src)`, `tree::green(nodes)`, `tree::green_of(src)` | The parser's nodes, in postorder; their green text as `Line`s in preorder (depth, head with flag suffixes, span, children); both at once. |
| `tree::green_text(text)` | Reads green text, as green.jl writes it, into `Line`s. |
| `tree::tree_is(lines)` | Matches a tree, as lines in preorder, line by line (`list_eq` of their `PartialEq`). A failure shows the smallest subtree that differs. |
| `tree::untokenize(head, flags)` | A head's name with its flags' suffixes, as JuliaSyntax writes it (`call-i`, `(-t`). |
| `names::names(k)` | A kind's name in Jattle and in Julia, or `None` for an operator outside ASCII. |

## Modules

| Module | What it has |
|---|---|
| `lib.rt` | `Piece`, `lex`, the matchers, and `Show` for pieces. |
| `names` | Kind and head names, written by `names.py` from `token.rt` and `tree.rt` (and `HEAD_NAMES` in tools/spec_parse.py). Run it when `Kind` or `Head` changes; the `match`es are exhaustive, so the build fails until it runs. |
| `tree` | Green trees: parsing, writing and reading green text, and `tree_is`. |
| `tests.rt` | The lexer's and the parser's unit tests, and the matchers' own. |

## How it is tested

The lexer's tests are this crate's tests. The matchers are proved (each `matches` returns its spec) and tested on their own (`kinds_match_by_their_numbers`, `a_token_failure_shows_the_tokens`). Planted bugs in `kind_is` and `TextOf` fail the build, and one in `lex` fails the lexer's tests.

The lexer's conformance test runs `tests/conformance/lexer/check` (`lexer_conformance`, a proved crate since #218) on each
corpus file. A difference prints as an `expect_that!` failure, with the file, the token and the byte where the lists part.

The parser's conformance test runs `tests/conformance/parser/check` on each file of the parse corpus, against its `.green`. Today 304 of the 312 trees agree. The other 8 are listed in `tests/conformance/parser/known_differences.txt` with their reason (literals' escapes, #70), and are checked to still differ, so one that starts to agree has to leave the list. Planted changes to a `.green` file, to that list, to `untokenize` and to tombstones each fail a test.

## Pitfalls

- **`Kind` has no `PartialEq`,** so compare kinds with `kind_is`, not `eq`. Deriving one would cost `syntax` a proof that grows with the square of its 127 kinds.
- **Import `expect`'s macros by name** (`use expect::{expect_that, verify_that};`). A macro of another crate isn't in scope otherwise.
- **The tests print,** so each is `#[partial]` with `requires io { [] ≡ io.old }` and `always io { ⊤ }`.
- **`tree_is` compares the green tree, not the diagnostics or the values** of the `.tree` files. Those wait on literal reading (#69, #70).
- **The tree tests take Julia's text as it is,** with real tabs written `\t`. `green_text` drops lines that don't read, so check the count of lines too where it matters.
