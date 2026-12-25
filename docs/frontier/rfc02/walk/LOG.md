# Log of `walk`

## Forecast (2026-12-25 11:30 UTC, before the work; left as it is)

- **Code:** 2,500 lines of Rattle for the walker, all unproved, no change to `eval`, `lower` or `cli`. The page: 300 lines of HTML and script.
- **Lines of the source:** statements have none. I expect to get them by lowering each statement a second time with marks in it, and checking that the code without the marks is the real code. Works for 95% of the conformance programs' statements; the rest fall back to the top-level statement's line.
- **The pasted line:** 600 to 900 characters for the bug, most of it the source. The state alone under 300.
- **What has no text form:** the program's syntax still to run, and the lowered code. Both can be made again from the source.
- **`back` after a million moves:** 0.5 s by replay from the start; under 20 ms with kept states.
- **Laws:** the output law holds on every program at once; the pasted line fails first on something in `Defs` (the type store or the method table).
- **Likeliest failure:** what "a line" is, when a call returns into the middle of one. `back` after `next` won't be the same place there.

## Where it stands (12:00 UTC)

All of the brief's "Do" and both items under "If there is time" exist and run. Left: the red team, the report.

| Piece | Where |
|---|---|
| The walker | `crates/verne/walk`, unproved, in Rattle's Rust dialect (`.rs`), where a bad index stops the program |
| The bug, the session, the page | `week.jl`, `session.txt`, `week.html` here; `demo.sh` makes the last two again |
| The wished session | `wished.md`, written before the code |
| The laws | `laws.sh [SEED [POINTS [FUEL [DIR]]]]`, 20 s; `make_programs.py` writes programs with more calls in them |
| Against the real binary | `against_verne.py WALK VERNE FILE...` |
| Two tasks, a mock-up | `tasks-mockup.html` |

## What is proved or measured, and where

Nothing is proved. Ran:

- 620 program files (all of `tests/conformance`, `tests/bench`): stdout, stderr and exit status as `verne --machine` (`against_verne.py`).
- The laws, on 171 conformance programs and the bug, and on 120 made programs: see the report for the counts. None broken in any run. (While building: one, a run that ends before its first statement could not be saved. Fixed.)
- Every top-level statement of those programs has exact lines and scopes. The line tables are accepted only if the marked code without its marks is the code that runs.
- `back` at 1.19 million moves: 0.1 ms median, 0.5 ms the first time; at 102 million moves 0.1 ms median. From the start again: 60 ms and 4.8 s. With 60,000 live objects 2.5 to 3 ms. Pinned to one core, on a busy machine: a hint.
- The bug's run as text: 718 characters in the middle of the run; the source has 795 bytes.

## Decisions, with reasons

1. **The machine is untouched, and the walker is a crate beside it** (`crates/verne/walk`). `State`, `Machine`, `Process` are public, so the walker drives the real `s_listen` one move at a time. `lower::run`'s `Running` is private, so the walker has its own loop over top-level statements, from the same public pieces (`begin_one`, `start_state`, `s_listen`, `uncaught`). The comparison with `verne --machine` is what checks that loop.
2. **Lines come from marks.** Before each source statement the walker puts a read of a global that no program can name, lowers, takes the marks out again, and compares with the code that really runs. Equal: the marks' places are the line table. Not equal: a coarser table. So a line table can be coarse but never of other code. After each mark it also reads every local's name: where that is a slot's read, the name is in scope.
3. **The bug is aliasing of a mutable struct.** A closure over a loop variable can't be the bug: Verne doesn't lower captures yet (`closure_ok`).
4. **What a stop is.** A line's start; or a call's return into the middle of a line, which is a stop of its own even if a line starts at the same machine state (the clock counts it). Without that no function of the place alone could undo both `next` over a call and `next` out of one.
5. **`back` is a function of the place, not of what was typed.** `undo` is the other thing.
6. **Two lines of text.** The state line holds the state and goes on without a replay. The moment line (P5's address) is shorter, and replays. Both hold the source, both are checked.
7. **`verne walk` is a small script for now** (`docs/frontier/rfc02/walk/verne`): `cli` belongs to nobody tonight and its `main` is proved.
8. **`more N` raises a limit** by adding N to every activation's fuel, in the state and in all kept ones. That is the state a run with N more from the start would have there; a law checks it.

## What failed, and why

- Reading an outer local's name inside an inner closure captures it, and changes the code. Inside such closures no names are read, and all of the closure's own slots are shown.
- `back into` first went to the last stop. After a call at the top that was always the return into the middle of line 31, which tells nobody anything. It goes to lines now.

## Next step

The red team's findings, then `R/night/reports/walk.md`.
