#!/bin/bash
# Runs the small probes under the command lines they compare; writes OUTDIR/misc.txt.
# Usage: run_misc.sh OUTDIR [POW_INPUTS]. POW_INPUTS defaults to 20,000 inputs from pow_model.py gen 20000 793.
set -u
out=${1:?outdir}; here=$(cd "$(dirname "$0")" && pwd); mkdir -p "$out"
J="nice -n 19 taskset -c 16-31 $HOME/.juliaup/bin/julia +1.14.0-rc1 --startup-file=no"
inputs=${2:-$out/pow_in_20000.txt}
[ -f "$inputs" ] || python3 -I "$here/pow_model.py" gen 20000 793 > "$inputs"
{
  echo "## pow_literal.jl"; $J "$here/probes/pow_literal.jl"
  for a in "" "--compile=min" "-O0" "-O1" "-C x86-64"; do
    echo "## muladd_modes.jl $a"; $J $a "$here/probes/muladd_modes.jl"
    echo "## nan_fma.jl $a"; $J $a "$here/probes/nan_fma.jl"
    echo "## pow_sites.jl $a"; $J $a "$here/probes/pow_sites.jl" "$inputs"
  done
  echo "## pow_accuracy.jl"; $J "$here/probes/pow_accuracy.jl"
  echo "## rounding.jl"; $J "$here/probes/rounding.jl"
} > "$out/misc.txt" 2>&1
