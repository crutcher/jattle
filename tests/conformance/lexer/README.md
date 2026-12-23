# lex_unproved: the proved lexer as a program

Runs the proved lexer ([`lexer::lexer::tokenize`](../../../crates/verne/lexer)) on standard input and writes
its tokens. The spec tools use it in place of evaluating the lexer's spec with `antt`:
[`tools/python/spec_lex.py --binary`](../../../tools/python/spec_lex.py) for large fuzzing runs against Julia's
lexer, and [`tools/python/spec_parse.py`](../../../tools/python/spec_parse.py) for the tokens it parses. The
lexer is proved to give what its spec gives; this driver is unproved because it only reads and
writes, with its own copy of the drivers' IO loop and decimal writer. #140 would have it use
[`driver_unproved`](../../driver) and then one proved `write_all`.

The package also holds [`julia_names.py`](julia_names.py), Julia's name for each of Verne's token
kinds, which `spec_lex.py`, `spec_parse.py`, `tools/python/classes.py` and
`crates/verne/syntax/matchers/names.py` import. [`check/`](check) is the lexer's conformance test on the
corpus, a crate of its own.

## Running it

```sh
bazel build //tests/conformance/lexer:lex_unproved
printf 'x = 1\n' | bazel-bin/tests/conformance/lexer/lex_unproved
```

- **Input:** Julia source, as bytes, on standard input.
- **Output:** one token a line, three decimal numbers separated by tabs: the kind's number
  (`lexer::kinds::code`), its code point (`lexer::kinds::point`, which is 0 for a kind that isn't a
  Unicode operator), and its length in bytes. `spec_lex.py` reads the number as the kind's place in
  `Kind` in `crates/verne/lexer/src/token.rt`.
- **Exit code:** 1 if reading or writing fails, and 0 otherwise.

## How it is checked

- **Unproved:** its IO. `tokenize`, `code` and `point` are proved against the lexer's spec.
- **Not run by presubmit,** which only builds it (`bazel build //...`). The spec tools run it by hand,
  from `bazel-bin`: build it first, or they run a stale binary.
- **Against Julia:** `spec_lex.py --binary` compares its tokens with what Julia's own lexer gives,
  file by file or on fuzzed texts.
- **The corpus** is checked through the lexer crate itself, not this binary, by
  [`check/`](check)'s `lex_test`.
