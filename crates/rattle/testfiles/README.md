# testfiles: reading files in tests

Rattle has no `include_bytes!`, and a `rattle_test` can't declare data files. So a test reads a file
in two steps:
- **`rattle_files`** (`bazel/files.bzl`), a Bazel macro, turns files into a crate of byte constants;
- **this crate** splits the bytes into lines, words or blocks, as spans that are proved to lie in the
  text, and looks files up by path.

The files are in the build, so a test reruns when one changes, and reading them needs no IO: a test
stays total and proved.

**Use it when** a test needs data that reads better as a file than as a literal: a corpus of cases,
expected output, or inputs too long for a line of source.

**Not for** large trees of files read at run time, such as a language's whole test suite. Those need
`rattle_test` to take `data`, which it doesn't yet.

## Embedding files

In a package of its own (a crate takes its package's `proofs/` and `specs/`):

```python
load("//bazel:files.bzl", "rattle_files")

rattle_files(
    name = "lexer_corpus",
    srcs = glob(["cases/**"]),
    strip = "tests/conformance/lexer/corpus/cases/",
)
```

The crate `lexer_corpus` then has, for each file, `pub const NAME: &[u8]`, named after its path less
`strip`, in capitals, with each other character made `_` (`cases/one.txt` is `ONE_TXT`, and
`nested/odd.name-1.bin` is `NESTED_ODD_NAME_1_BIN`). `FILES` holds every `(path, bytes)` pair, in
the order given. A test names the crate in `test_deps`.

## Reading them

```rust
use lexer_corpus::{CASES_TXT, FILES};
use testfiles::{blocks, find, lines, words};

for (start, end) in blocks(CASES_TXT) {
    let case = &CASES_TXT[start..end];    // no bounds check to prove: the span lies in the text
    for (a, b) in lines(case) { .. }
}
let expected = find(FILES, b"expected/one.txt");
```

| Function | Gives | Contract |
|---|---|---|
| `lines(text)` | each line, without its `\n`; a last line with no `\n` counts, and an empty text has none | `specs.Spans (length text) result` |
| `words(text)` | each run of non-space bytes (space, tab, `\r` and `\n` are space) | `specs.Spans` |
| `blocks(text)` | each run of lines between blank lines, without the `\n` that ends its last line | `specs.Spans` |
| `find(files, path)` | the bytes of the file at `path`, or `None` | none |
| `is_space(b)` | whether `b` is a space, a tab, `\r` or `\n` | none |

`specs.Spans n spans` says that each `(start, end)` has `start ≤ end ≤ n`, so slicing the text with
it is proved safe. To slice with a span taken by index (`let (a, b) = spans[1]`), add
`Rattle.testfiles.specs`' `Spans-at` to the crate's `default_tactic`: it gives that one span's bounds.

## How it is checked

- **Proofs:** each function is total, and the three splitters are proved to give spans in the text.
- **Tests:** `crates/rattle/testfiles/tests`, with fixtures that `rattle_files` embeds
  (`crates/rattle/testfiles/tests/data`): exact spans for each splitter, a corpus read by blocks, and a file
  whose bytes are a quote, a backslash, a newline, 0 and `0xff`, embedded and read back exactly.

## Pitfalls

- **No spaces in a file's path:** they split the generator's arguments.
- **`rattle_files` needs a package of its own.**
- **Big files make big crates.** Each file is a byte literal in generated source, which every build of
  a test that names it compiles.
