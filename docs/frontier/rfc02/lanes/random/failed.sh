#!/bin/bash
# failed.sh: the seeds of failed.txt again (generator, seed), eight processes. Prints what isn't the same, and counts.
cd "$(dirname "$0")"; J=${JULIA:-/home/dev/.local/opt/julia-1.14.0-rc1/bin/julia}; T=$(mktemp -d)
for g in 1 2 3; do awk -v g=$g '$1==g{print $2}' ${1:-failed.txt} | xargs -n 18 echo $g; done | awk 'NF>1' | xargs -P 8 -L1 bash -c 'g=$0; timeout 170 nice -n 19 '$J' --startup-file=no rnd.jl $g seeds "$@" > '$T'/$g.$1 2>&1'
cat $T/* | grep "^SEED" | awk '{print $3}' | sort | uniq -c; for f in $T/*; do g=$(basename $f | cut -d. -f1); grep "^SEED" $f | grep -v " same \| nanbits \| no " | sed "s/^SEED/$g/"; done > last.txt; rm -r $T
