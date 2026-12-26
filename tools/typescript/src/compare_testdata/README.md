# compare_testdata

Recorded outputs of the reference Julia (1.14.0-rc1, `julia -O1 --startup-file=no`), on which
`compare.test.ts` tests each `# compare:` mode of `src/compare.ts` (#1535). Each program `NAME.jl` was
run as `/home/user/prog/NAME.jl` with `HOME=/home/user` (recorded elsewhere, and that prefix rewritten,
so that no machine's paths are kept): `NAME.stdout` and `NAME.stderr` are its streams, and
`merged.both` is both through one pipe (`2>&1 | cat`). Empty streams aren't kept.

- `worlds.jl`: #773's program, whose report names `@world(Point, 44544:44548)` (#956).
- `gensyms.jl`: `gensym` names, beside closure names that look like them (`#h##0`).
- `addresses.jl`: a pointer, printed with its address.
- `frames.jl`: a `MethodError` with a stack trace of user frames, and the paths in it.
- `merged.jl`: a print, a warning, a print, and an error, in that order.
- `structure_dict.jl` (#1537): a `Dict`, a `Set` and an `IdDict` keyed by mutable objects, which Julia
  prints in an order that changes from run to run. `structure_dict.stdout` and `structure_dict.again`
  are two runs of it: the same values, different bytes.
- Six traces for the `frames` mode (#1544), each a program `frames_NAME.jl` and its `frames_NAME.stderr`:
  - `frames_top`: an error at top level, thrown by Base's `error`;
  - `frames_deep`: an error two calls deep;
  - `frames_base`: Base's `map` between the user's frames, and the user's own frame `[inlined]`;
  - `frames_inlined`: an `@inline` callee;
  - `frames_repeated`: unbounded recursion, folded as `repeated 79984 times`;
  - `frames_mutual`: mutual recursion, a fold two frames long with two more frames after it.
