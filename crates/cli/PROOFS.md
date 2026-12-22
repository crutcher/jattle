# cli: proof ledger

What `cli` claims, and how each claim stands (#369; the format is `tools/proof_ledger.py`'s).

| Id | Claim | Status | Rests on |
|---|---|---|---|
| `cli.interpret` | `interpret_line` is `specs.interpret`: a file's ending, output, log records and line | proved: `interpret_line` | `syntax.parse_validated`, `ast.to_expr`, `lower.run_program` |
| `cli.stderr_report` | `stderr_report` and `render_logs` are the default binding's renderings (#367) | proved: `stderr_report` | `cli.syntax_report` |
| `cli.syntax_report` | `syntax_report` is a syntax error's report, as `specs.syntax_report` | proved: `syntax_report` | |
| `cli.julia` | `jattle FILE` writes what `julia FILE` writes: stdout, the status line and warnings, and a syntax error's whole stderr | checked: `runs_as_julia`, `reports_syntax_errors_as_julia` and `difftest cli stderr` | `lower.julia` |
| `cli.session` | `session` is `specs/Session.antt`'s pseudo-main: every effect of `jattle FILE` (its writes and its exit status), from its arguments and the file it read | proved: `session` | `cli.interpret`, `cli.stderr_report` |
| `cli.wanted_file` | `wanted_file` is the one file the session reads | proved: `wanted_file` | |
| `cli.binary` | the binary performs exactly `session`'s effects, and reads only `wanted_file`'s file | checked: `tools/binary_check.py`, on the conformance programs through the binary, byte for byte | `cli.session`, `cli.wanted_file` |
| `cli.binary-claimed` | the binary's IO is claimed by Rattle (`Kept`, `OpensOnly`) | open: #313 | `cli.binary` |
