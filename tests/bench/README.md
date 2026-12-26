# tests/bench: programs to time

Julia programs that each spend their time on one thing, for `tools/typescript/src/bench.ts` to time under
`verne` and Julia (#121). [`docs/design/speed.md`](../../docs/design/speed.md) has the last times and says
where they go.

    bun tools/typescript/src/bench.ts [--julia] [--runs N] [--only TEXT] BINARY...

- Each program runs in `verne` today, prints one number, and takes a few seconds at most.
- Its first line says what it times, and how many turns or calls that is.
- `many_functions` isn't a file here: the runner writes it, since it is 500 functions that differ by name.
- To add one, add the file. The runner takes every `.jl` here, and fails if two binaries print different
  things.

These aren't tests: presubmit doesn't time anything. For Rattle functions rather than whole programs,
use `crates/rattle/bench` (#1063).
