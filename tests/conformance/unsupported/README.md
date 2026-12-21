# Programs Jattle must refuse (#5)

Each `X.jl` here is a valid Julia program, which Julia 1.14 runs without error. It uses something
that Jattle doesn't support yet. `X.refused` is what Jattle must give for it: the status line
`not supported by jattle yet`, then what the program printed before that. A wrong answer or another
error fails the test (`run_check`'s `refuses_what_it_cannot_run`), so a gap shows as a refusal,
never as a result.

`regenerate.sh` checks that Julia runs each program without error. When Jattle comes to support one,
move it to `run/`, where Julia's output is expected.
