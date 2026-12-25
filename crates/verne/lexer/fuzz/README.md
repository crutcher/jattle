# lexer_fuzz: the lexer's laws, fuzzed

`lexer_fuzz` runs the lexer's laws, the properties of [`lexer_testing`](../testing/README.md)'s `laws`,
on arbitrary bytes and Julia-like text for as long as it is given, with
[`fuzz`](../../../rattle/fuzz/README.md) (#1716, after #124). `bazel test` runs the same properties on 500
cases each. Each law reports every token's kind as a feature, so the fuzzer keeps a text that reaches a
kind none had, and builds on it.

## Running it

```
bazel build //crates/verne/lexer/fuzz:lexer_fuzz
bazel-bin/crates/verne/lexer/fuzz/lexer_fuzz --list
bazel-bin/crates/verne/lexer/fuzz/lexer_fuzz Prefixes --seconds 60 --seed 7
```

- **Keep what it finds** with `--corpus DIR`; the next run with the same directory replays it first.
- **Input:** the names of the laws to run (`Lossless`, `NoEnd`, `Prefixes`; all three if none is named),
  and a budget for each. The [`fuzz` README](../../../rattle/fuzz/README.md#a-fuzz-binary) lists the
  options.
- **Output:** on standard error, a line for each law, ending with how many features it saw: the number
  of token kinds reached (`kinds::code`, 131 codes, one of them `EndMarker`).
- **Exit code:** 0 if every law held, 1 if one failed, 2 if the command line is wrong, or the corpus can't
  be read or written or has a damaged stream.

## How it is checked

- **Proved never to panic,** and memory safe.
- **What a run does** is `fuzz`'s, with its own proofs and tests. `main` is one macro call.
- **That a false law is found** and shrunk is tested in `lexer_testing` (`finds_a_false_law`).
- **A run:** 60 seconds of each law with `--seed 7` held (`Lossless` 9.1 million cases, `NoEnd` 6.1
  million, `Prefixes` 6.1 million, on 2026-12-25), and each saw 129 features: every kind `lex` makes, of
  the 131 codes (it never makes `Unsupported`, and `EndMarker` is the parser's). No law failed, so there
  is no find to file; the one find so far, `<--` against `<-`, was in the law, and gave `Prefixes` its
  window (`lexer_testing`'s `lookahead_find`).
