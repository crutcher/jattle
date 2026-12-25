# Log of `walk`

## Forecast (2026-12-25 11:30 UTC, before the work; left as it is)

- **Code:** 2,500 lines of Rattle for the walker, all unproved, no change to `eval`, `lower` or `cli`. The page: 300 lines of HTML and script.
- **Lines of the source:** statements have none. I expect to get them by lowering each statement a second time with marks in it, and checking that the code without the marks is the real code. Works for 95% of the conformance programs' statements; the rest fall back to the top-level statement's line.
- **The pasted line:** 600 to 900 characters for the bug, most of it the source. The state alone under 300.
- **What has no text form:** the program's syntax still to run, and the lowered code. Both can be made again from the source.
- **`back` after a million moves:** 0.5 s by replay from the start; under 20 ms with kept states.
- **Laws:** the output law holds on every program at once; the pasted line fails first on something in `Defs` (the type store or the method table).
- **Likeliest failure:** what "a line" is, when a call returns into the middle of one. `back` after `next` won't be the same place there.

## Where it stands

Reading done, forecast written. No build before the quiet file goes away.

## What is proved or measured, and where

## Decisions, with reasons

1. **The machine is untouched, and the walker is a crate beside it** (`crates/verne/walk`). `State`, `Machine`, `Process` are public, so the walker drives the real `s_listen` one move at a time. `lower::run`'s `Running` is private, so the walker has its own loop over top-level statements, from the same public pieces (`begin_one`, `start_state`, `s_listen`, `uncaught`). The law "same output as `verne --machine`" is what checks it.
2. **Lines come from marks.** Before each source statement the walker puts a read of a global that no program can name, lowers, takes the marks out again, and compares with the code that really runs. Equal: the marks' places are the line table. Not equal: a coarser table, and the walker says so. So a line table can be coarse but never wrong about the code.

## What failed, and why

## Next step

Write the wished session (`docs/frontier/rfc02/walk/wished.md`), then the crate.
