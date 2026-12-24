#!/bin/bash
# Runs probes/*.jl under each command line of RFC 08's experiment 1 and writes OUTDIR/LABEL/NAME.{out,err};
# then lists, for each probe, the stdout lines that vary between command lines.
# Usage: run_probes.sh OUTDIR. Low priority, on cores 16-31.
set -u
out=${1:?outdir}; here=$(cd "$(dirname "$0")" && pwd)
J="nice -n 19 taskset -c 16-31 ${JULIA_RC1:-julia +1.14.0-rc1} --startup-file=no"
N="nice -n 19 taskset -c 16-31 ${JULIA_NIGHTLY:?set JULIA_NIGHTLY to the 2026-12-23 nightly julia} --startup-file=no"
O="nice -n 19 taskset -c 16-31 ${JULIA_1_12:?set JULIA_1_12 to a Julia 1.12.6} --startup-file=no"
run() { label=$1; shift; mkdir -p "$out/$label"; for p in "$here"/probes/*.jl; do n=$(basename "$p" .jl)
  "$@" "$p" > "$out/$label/$n.out" 2> "$out/$label/$n.err"; done; }
run default $J
run default2 $J
run min $J --compile=min
run O0 $J -O0
run O1 $J -O1
run x86-64 $J -C x86-64
run haswell $J -C haswell
run t4 $J -t 4
run nightly $N
run v1.12 $O
# io.jl through a pipe and into a file, stderr merged
for label in default min; do
  case $label in default) X=$J;; min) X="$J --compile=min";; esac
  $X "$here/probes/io.jl" 2>&1 | cat > "$out/$label/io.pipe"
  $X "$here/probes/io.jl" > "$out/$label/io.file" 2>&1
  script -qfec "$X $here/probes/io.jl" /dev/null | tr -d '\r' > "$out/$label/io.pty"
done
