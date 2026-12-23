# unicode: Julia's Unicode tables, and one proved lookup for all of them

Julia's character properties, generated from the reference Julia (1.14.0-rc1: utf8proc 2.12.0, Unicode
18.0.0) by `tools/julia/unicode_tables.jl`, each as a run table: the first code point of each run, rising
from 0, and the run's value. `lookup` finds a code point's run by binary search, and is proved once, for
any sorted table, to give what a linear scan of the runs gives (`specs.Runs.run_value`). Each table then
proves that it is sorted by computation, at the call. It came out of RFC 09 (`docs/frontier/rfcs/09-foreign-surface-and-text.md`):
the first table is `isprint`'s, moved out of `lexer` so that `syntax`'s `repr` and, later, `base`'s don't
depend on the lexer for it. A util crate may not depend on `verne/`, so it owns its linear spec.

**Use it when** you need one of Julia's Unicode properties of a code point: today `is_print`.
**Not for** the lexer's own classes (identifier and operator characters, widths), which are still
`lexer`'s `unicode` module, nor for decoding UTF-8, which is [`utf8`](../utf8).

## What it offers

| Item | Contract in words |
|---|---|
| `lookup(p, starts, values)` | Requires `starts` rising (`runs.sorted`), starting at 0, and a value for each; gives the value of the last run whose start is at most `p` (`runs.run_value p 0 starts values`). |
| `print::STARTS`, `print::VALUES` (generated) | `isprint` as runs: 1,481 of them, value 1 where printable. |
| `print::is_print(p)` | Julia's `isprint` of code point `p` (`specs.Print.is_print`), on every code point, ASCII and surrogates included. |

## How it is checked

- **Proofs:** `bazel build //crates/util/unicode` proves `lookup` against `run_value` for any sorted table
  (`proofs/Search.antt`'s `run_value-at`, with the loop's invariant in `proofs/Invariants.antt`), and
  each table's sortedness by computation where its lookup calls `lookup`. Each table's answer is
  generated with it (`proofs/Tables.antt`). A planted unsorted entry in
  `print::STARTS`, an off-by-one in the search, a wrong comparison in `is_print` and an `assert!` that
  can fail were each refused (`docs/frontier/reviews/09/migration/plants.json`). The root is `#![total]`
  and `#![never_panics]`; only the test, whose `assert!`s can fail, opts out with `panics_only_if { ⊤ }`.
- **Against Julia:** the generated table *is* the spec, so only a test ties it to Unicode.
  The generator reads Julia's own `isprint` on all 1,114,112 code points, so the table is Julia's as
  written; `unicode_test` checks known values of the lookup. The built lookup is compared with rc1's
  `isprint` on all 1,114,112 code points by `docs/frontier/reviews/09/migration/compare.jl` and its
  driver: none differ, and a run boundary moved by one is caught.
- **Up to date:** presubmit's generated-files check (`tools/python/generated.py`) reruns the generator
  under the reference Julia and compares `src/print.rt`, `specs/Print.antt` and `proofs/Tables.antt`,
  headers included, so a table from another utf8proc or Unicode version fails it. Without the reference
  Julia the check is skipped.

## Pitfalls

- **A table's lookup must call `lookup` with the table's own constants,** so that its sortedness is
  computed on them; a copy of the table in a spec would be a second table to keep in step.
