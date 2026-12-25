# One table migration: `isprint` out of the lexer

RFC 09's follow-up, item 4. Julia's `isprint` table moved from `crates/verne/lexer` (739 ranges, scanned
linearly) to a new crate, `crates/util/unicode` (1,481 runs, binary search, the table spike's lookup and
lemma). `syntax`'s `repr` now takes it from there.

## What changed

| Where | Change |
|---|---|
| `crates/util/unicode` (new) | 569 lines. 279 are generated (`src/print.rt`, `specs/Print.antt`); `lookup`, `specs/Runs.antt` and `proofs/` are the table spike's, renamed; `proofs/Lib.antt` adds one answer, `print-is_print-returns`. |
| `tools/julia/unicode_tables.jl` | Stops writing `PRINT` into the lexer, and writes the unicode crate's two files (+55 lines, −2). |
| `crates/verne/lexer` (generated) | `PRINT`, `is_print` and its answer gone: `src/unicode.rt` −134 lines, `specs/Unicode.antt` −4, `proofs/UnicodeTables.antt` −4 (and one name less in two import lines). |
| `crates/verne/syntax` | 3 lines: a dependency (`BUILD.bazel`), an import (`specs/Validate.antt:9`), a call (`src/messages.rt:82`). |
| `crates/README.md`, `crates/util/README.md` | The new crate listed. |

No proof was edited by hand beyond imports. The generated `is_print` answer left the lexer with its
table. It took two `.dev` cycles and one build.

## How it is checked

- `bazel build //crates/util/unicode //crates/verne/lexer //crates/verne/syntax` proves all three.
- `plants.json` (run with `tools/python/plant.py`) plants an unsorted entry in `print::STARTS`, an
  off-by-one in the search and a wrong comparison in `is_print`. Each is refused.
- Build times weren't recorded: the machine was under heavy contention. They can be rerun on a quiet
  machine if needed.
- `unicode_test`, `lexer_test`, `syntax_matchers_test` and the lexer and parser conformance tests pass.
