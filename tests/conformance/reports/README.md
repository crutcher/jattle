# Reports of errors at run time

Each program ends in an error at run time. Its `.err` file is all that `julia FILE` writes to stderr
(Julia 1.14.0-rc1, from `../regenerate.sh`), with the program's path written `FILE` and the stack
trace cut: from `Stacktrace:` to the line before `in expression starting at`, which Jattle doesn't
write. `run_check`'s `reports_runtime_errors_as_julia` compares `jattle FILE`'s stderr with it (#642).

`known_differences.txt` lists the reports Jattle doesn't write yet, each with its issue.
