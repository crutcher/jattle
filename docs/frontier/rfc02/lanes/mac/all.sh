#!/bin/bash
# all.sh [FILE] [names..]: check.jl over the whole set on the Mac. Output in results/check$OUT.txt.
cd "$(dirname "$0")/.."; mac/sync.sh tr set mac; F=${1:-set/set.jl}; shift; mkdir -p results
N=${*:-$(grep -E '^module ' $F | awk '{print $2}' | grep -v -E '^(LoopSet|LoopSealed|Inputs)$' | tr '\n' ' ')}
mac/on.sh "ONLY=${ONLY:-nothing} TRACE=$TRACE H=$H W=$W LIMIT=$LIMIT bash mac/par.sh $F $N" | tee results/check${OUT}.txt
