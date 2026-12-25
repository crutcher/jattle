# cli: proof ledger

What `cli` claims, and how each claim stands (#369; the format is `tools/python/proof_ledger.py`'s).

| Id | Claim | Status | Rests on |
|---|---|---|---|
| `cli.interpret_trace` | `interpret_trace` is `specs.interpret`'s ending, with everything the run did in order (`specs.run_trace`: each write on either stream and each log record) and its line (#957) | proved: `interpret_trace` | `syntax.parse_validated`, `ast.to_expr`, `lower.run_program` |
| `cli.interpret` | `interpret_line` is `specs.interpret`: a file's ending, output, log records and line, the trace split in two | proved: `interpret_line` | `cli.interpret_trace` |
| `cli.stderr_report` | `stderr_report` and `render_logs` are the default binding's renderings (#367) | proved: `stderr_report` | `cli.syntax_report` |
| `cli.syntax_report` | `syntax_report` is a syntax error's report, as `specs.syntax_report` | proved: `syntax_report` | |
| `cli.julia` | `verne FILE` writes what `julia FILE` writes: stdout, the status line and warnings, and a syntax error's whole stderr | checked: `runs_as_julia`, `reports_syntax_errors_as_julia` and `difftest cli stderr` | `lower.julia` |
| `cli.session` | `session` is `specs/Session.antt`'s pseudo-main: every effect of `verne FILE` (its writes, in the order the run made them on either stream, and its exit status), from its arguments, the working directory, which of the path's prefixes is the home directory, and the file it read; it names the file by its resolved path, and as `~/…` on the frame and warning lines | proved: `session` | `cli.interpret_trace`, `cli.stderr_report`, `cli.resolve`, `cli.shown` |
| `cli.wanted_file` | `wanted_file` is the one file the session reads, by its resolved path | proved: `wanted_file` | `cli.resolve` |
| `cli.resolve` | `paths::resolve` is `specs/Paths.antt`'s `resolve`: the path joined to the working directory and normalized (a stack of segments; `..` pops) | proved: `resolve` | |
| `cli.shown` | `paths::shown` is `specs/Paths.antt`'s `shown`: the first prefix the tags write otherwise (`~`), then the rest verbatim | proved: `shown` | |
| `cli.shown-julia` | the frame and warning lines name the file as Julia's `contractuser` does, for `HOME` | checked: `tools/python/binary_check.py`, with the work directory as `HOME`; Julia's `~user` form and its `/etc/passwd` fallback are #572 | `cli.shown` |
| `cli.resolve-julia` | `specs.Paths.resolve` is Julia's `abspath` (`normpath(joinpath(pwd(), p))`) | checked: `difftest cli abspath` | `cli.resolve` |
| `cli.binary` | the binary performs exactly `session`'s effects, given the working directory, and reads only `wanted_file`'s file: `main` is a thin wrapper around the proved pseudo-main (reads its arguments and that file, then performs the effects in order), accepted by inspection (#313) | checked: `tools/python/binary_check.py`, on the conformance programs through the binary, byte for byte, the file named by its absolute path, and with both streams in one pipe for the programs that warn (#957) | `cli.session`, `cli.wanted_file` |
| `cli.binary-claimed` | beyond inspection, the wrapper's IO is also claimed by Rattle (`Kept`, `OpensOnly`): needs a confined stderr in Rattle's std | open: #556 | `cli.binary` |
| `cli.marks` | every function ends and never panics, but those that state an exemption with its reason (`#[partial]` for a printer or a test, `panics_only_if` for an abort by design), and `interpret_deep`, which ends whenever its caller may take two more locks (its thread, #950); a caller's proof uses both | proved: `marks` | |
