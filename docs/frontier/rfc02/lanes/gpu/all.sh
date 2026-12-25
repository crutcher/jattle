#!/bin/bash
# all.sh FILE [names]: gpu/check.jl for each loop, four at a time. Output in results/gpu$OUT.txt.
cd "$(dirname "$0")/.."; F=${1:-set/set.jl}; shift; T=$(mktemp -d); J=${JULIA:-/home/dev/.local/opt/julia-1.14.0-rc1/bin/julia}
N=${*:-$(grep -E '^module ' $F | awk '{print $2}' | grep -v -E '^(LoopSet|LoopSealed|Inputs)$')}
printf '%s\n' $N | xargs -P 4 -I{} bash -c "timeout ${LIMIT:-150} nice -n 19 $J --startup-file=no gpu/check.jl $F {} > $T/{} 2>&1 || echo ' stopped' >> $T/{}"
for n in $N; do head -${H:-1} $T/$n | cut -c1-${W:-200}; done | tee results/gpu$OUT.txt; rm -r $T
