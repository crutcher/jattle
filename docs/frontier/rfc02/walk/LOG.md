# Log of `walk`

## Forecast (2026-12-25 11:30 UTC, before the work; left as it is)

- **Code:** 2,500 lines of Rattle for the walker, all unproved, no change to `eval`, `lower` or `cli`. The page: 300 lines of HTML and script.
- **Lines of the source:** statements have none. I expect to get them by lowering each statement a second time with marks in it, and checking that the code without the marks is the real code. Works for 95% of the conformance programs' statements; the rest fall back to the top-level statement's line.
- **The pasted line:** 600 to 900 characters for the bug, most of it the source. The state alone under 300.
- **What has no text form:** the program's syntax still to run, and the lowered code. Both can be made again from the source.
- **`back` after a million moves:** 0.5 s by replay from the start; under 20 ms with kept states.
- **Laws:** the output law holds on every program at once; the pasted line fails first on something in `Defs` (the type store or the method table).
- **Likeliest failure:** what "a line" is, when a call returns into the middle of one. `back` after `next` won't be the same place there.

## Where it stands (12:25 UTC)

All of the brief's "Do" and both items under "If there is time" exist and run. A first red team found that the main claim was false in ordinary programs; its findings are fixed. A second one is at work on the new build.

| Piece | Where |
|---|---|
| The walker | `crates/verne/walk`, unproved, in Rattle's Rust dialect (`.rs`), where a bad index stops the program |
| The bug, the session, the page | `week.jl`, `session.txt`, `week.html` here; `demo.sh` makes the last two again |
| The wished session | `wished.md`, written before the code |
| The laws | `laws.sh [SEED [POINTS [FUEL [DIR]]]]`, 20 s; `make_programs.py DIR COUNT SEED` writes programs with more calls and scopes in them |
| Against the real binary | `against_verne.py WALK VERNE FILE...` |
| Lines against Julia's own lowering | `walk --lines FILES > TABLE; julia lines_against_julia.jl TABLE` |
| Sessions that were wrong once | `cases.sh`, `cases/` |
| Two tasks, a mock-up | `tasks-mockup.html` |

## What is proved or measured, and where

Nothing is proved. Ran, on the build after the red team's fixes:

- 970 program files (`tests/conformance`, `tests/bench`, 350 made ones): stdout, stderr and exit status as `verne --machine`.
- 18 laws, four rounds on 173 programs (conformance and the bug) and on 150 and 200 made ones, two of the rounds with small limits: 30,407 tries, none broken.
- The lines of 3,168 statements of `tests/conformance/run` are those of JuliaLowering (rc1), both ways round; 74 structs are left out.
- Every top-level statement of those programs has exact lines and scopes. When one hasn't, the walker says so. A line table is accepted only if the marked code without its marks is the code that runs.
- After 1.19 million moves: `back` 0.11 ms (median of 200), the first one from the end 0.6 ms, any place 0.7 to 1.0 ms (worst 2.0), from the start again 61 to 80 ms.
- After 102 million: `back` 0.11 ms, the first one 70 ms, any place 81 ms (worst 126), from the start again 5.4 s.
- With 60,000 live objects: `back` 4.8 ms, the state's line 245,489 characters.
- These times: one core each, on a busy machine. One binary under two names agreed within 3% on `back`; still a hint.
- The bug's run at step 43 as text: 720 characters with the state, 356 as an address that replays. The source has 795 bytes.

## Decisions, with reasons

1. **The machine is untouched, and the walker is a crate beside it** (`crates/verne/walk`). `State`, `Machine`, `Process` are public, so the walker drives the real `s_listen` one move at a time. `lower::run`'s `Running` is private, so the walker has its own loop over top-level statements, from the same public pieces (`begin_one`, `start_state`, `s_listen`, `uncaught`). The comparison with `verne --machine` is what checks that loop.
2. **Lines come from marks.** Before each source statement the walker puts a read of a global that no program can name, lowers, takes the marks out again, and compares with the code that really runs. Equal: the marks' places are the line table. Not equal: a coarser table. So a line table can be coarse but never of other code. After each mark it also reads every local's name: where that is a slot's read, the name is in scope.
3. **The bug is aliasing of a mutable struct.** A closure over a loop variable can't be the bug: Verne doesn't lower captures yet (`closure_ok`).
4. **What a stop is.** A line's start; or a call's return into the middle of a line, which is a stop of its own even if a line starts at the same machine state (the clock counts it). Without that no function of the place alone could undo both `next` over a call and `next` out of one.
5. **`back` is a function of the place, not of what was typed.** `undo` is the other thing.
6. **Two lines of text.** The state line holds the state and goes on without a replay. The moment line (P5's address) is shorter, and replays. Both hold the source, both are checked.
7. **`verne walk` is a small script for now** (`docs/frontier/rfc02/walk/verne`): `cli` belongs to nobody tonight and its `main` is proved.
8. **`more N` raises a limit** by adding N to every activation's fuel, in the state and in all kept ones. That is the state a run with N more from the start would have there; a law checks it.

9. **A pasted state is trusted until you type `check`.** The line's hash finds damage. A forger can make a good hash. `check` replays the program from its start and compares the whole moment, code and output. It isn't done on every paste, because it costs a replay.

## What failed, and why

- **The first version of the claim.** At 12:00 this log said that all lines and scopes were exact. The laws held, and a red team still broke it in ordinary programs: wrong names inside inner functions, the line not given back after a nested block, `when` blind to the last line, a break missed when a line's end made it true. The laws had compared the walker with itself. The new ones compare it with what the program prints.
- Reading an outer local's name inside an inner function captures it, and changes the code. So each name of an inner function is tried alone, and one that captures is left out.
- Finding a nested block's end by putting `nothing` in the place of its last statement: that takes away a local's first assignment, and with it the scope of later code. `nothing` goes after the statement now.
- `back into` first went to the last stop. After a call at the top that was always the return into the middle of line 31, which tells nobody anything. It goes to lines now.

## Next step

The red team's findings, then `R/night/reports/walk.md`.
