# Programs that end in a syntax error (#533)

Each `X.jl` here ends in a syntax error. `X.err` is all that `julia X.jl` (Julia 1.14) writes to stderr,
with its absolute path written `FILE` (the folder's default comparison mode, `paths`, in
[`../compare_defaults.txt`](../compare_defaults.txt)), as `regenerate.sh` writes it:
- the log records of the statements that ran before the error;
- `ERROR: LoadError: ` and the `ParseError`'s text (the source, a marker line, the message);
- the stack frame at the error node Julia lifts;
- `in expression starting at` that node's line.

`run_check`'s `reports_syntax_errors_as_julia` checks that `verne` writes the same: `cli::render_logs`
then `cli::stderr_report`, the file named `FILE`.

Not here: a file whose first byte is `)` or `]`, on which Julia 1.14.0-rc1 fails an assertion (#537).
