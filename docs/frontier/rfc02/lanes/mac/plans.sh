#!/bin/bash
# plans.sh [FILE] [names..]: plans.jl over all loops, six processes side by side.
cd "$(dirname "$0")/.."; mac/sync.sh tr set; F=${1:-set/set.jl}; shift
N=(${*:-$(grep -E '^module ' $F | awk '{print $2}' | grep -v -E '^(LoopSet|LoopSealed|Inputs)$')}); C=""
for g in 0 1 2 3 4 5; do m=""; for i in "${!N[@]}"; do [ $((i % 6)) = $g ] && m="$m ${N[$i]}"; done; [ -n "$m" ] && C="$C \$JULIA --startup-file=no tr/plans.jl $F $m > tmp/pl$g 2>&1 & " || C="$C : > tmp/pl$g; "; done
mac/on.sh "$C wait; cat tmp/pl?"
