# lex_unproved: the proved lexer as a program

Runs the proved lexer ([`lexer::lexer::tokenize`](../../../crates/verne/lexer)) on standard input and writes
its tokens. The spec tools use it in place of evaluating the lexer's spec with `antt`:
[`tools/typescript/src/spec_lex.ts --binary`](../../../tools/typescript/src/spec_lex.ts) for large fuzzing runs against Julia's
lexer, and [`tools/typescript/src/spec_parse.ts`](../../../tools/typescript/src/spec_parse.ts) for the tokens it parses. The
lexer is proved to give what its spec gives; this driver is unproved because it only reads and
writes, through [`driver`](../../driver).

The package also holds [`julia_names.py`](julia_names.py), Julia's name for each of Verne's token
kinds and tree heads (`HEAD_NAMES`), which `crates/verne/syntax/matchers/names.py` imports
(`tools/typescript/lib/julia_names.ts` is its TypeScript copy, for `classes.ts`, `spec_lex.ts` and `spec_parse.ts`, kept the same by a test). [`check/`](check) is the lexer's conformance test on the
corpus, a crate of its own.

## Running it

```sh
bazel build //tests/conformance/lexer:lex_unproved
printf 'x = 1\n' | bazel-bin/tests/conformance/lexer/lex_unproved
```

- **Input:** Julia source, as bytes, on standard input.
- **Output:** one token a line, three decimal numbers separated by tabs: the kind's number
  (`lexer::kinds::code`), its code point (`lexer::kinds::point`, which is 0 for a kind that isn't a
  Unicode operator), and its length in bytes. `spec_lex.ts` reads the number as the kind's place in
  `Kind` in `crates/verne/lexer/src/token.rt`.
- **Exit code:** 1 if reading or writing fails, and 0 otherwise.

## How it is checked

- **Unproved:** its IO. `tokenize`, `code` and `point` are proved against the lexer's spec.
- **Not run by presubmit,** which only builds it (`bazel build //...`). The spec tools run it by hand,
  from `bazel-bin`: build it first, or they run a stale binary.
- **Against Julia:** `spec_lex.ts --binary` compares its tokens with what Julia's own lexer gives,
  file by file or on fuzzed texts.
- **The corpus** is checked through the lexer crate itself, not this binary, by
  [`check/`](check)'s `lex_test`.
