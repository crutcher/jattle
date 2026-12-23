#!/bin/bash
# Runs reductions.jl under each command line of RFC 08's experiment 1; writes red.<label>.txt into $1.
# Usage: run_reductions.sh OUTDIR. Low priority, on cores 16-31.
set -u
out=${1:?outdir}; here=$(cd "$(dirname "$0")" && pwd); mkdir -p "$out"
J="nice -n 19 taskset -c 16-31 $HOME/.juliaup/bin/julia +1.14.0-rc1 --startup-file=no"
run() { label=$1; shift; $J "$@" "$here/reductions.jl" > "$out/red.$label.txt" 2>&1; }
run default
run default2
run min --compile=min
run O0 -O0
run O1 -O1
run x86-64 -C x86-64
run haswell -C haswell
run x86-64-min -C x86-64 --compile=min
