#!/bin/bash
# export.sh FOLDER: runs export.jl for every program of FOLDER/list, 16 at a time
cd "$1"; J=${JULIA:-$HOME/.local/opt/julia-1.14.0-rc1/bin/julia}; D=$(dirname "$(readlink -f "$0")")
xargs -a list -P 16 -L 1 sh -c 'nice -n 19 timeout 600 '$J' -O1 --startup-file=no '$D'/export.jl "$1" "$0.q" "$0.x" 2>"$0.err" >/dev/null || echo "exit $? $0"'
