#!/bin/sh
# Runs each program here on the reference Julia, six at once, and writes what it prints to NAME.out, without
# paths and without the stack trace: `JULIA=path/to/julia sh run.sh`.
cd "$(dirname "$0")" || exit 1
export HERE="$PWD" SHORT="$(pwd | sed "s#^$HOME#~#")" JULIA="${JULIA:-julia}"
ls *.jl | xargs -P 6 -I{} sh -c '
    "$JULIA" --startup-file=no --color=no "$1" 2>&1 |
        sed -e "s#$HERE/##g" -e "s#$SHORT/##g" -e "/^Stacktrace:/,/^in expression/{/^in expression/!d}" > "${1%.jl}.out"' _ {}
