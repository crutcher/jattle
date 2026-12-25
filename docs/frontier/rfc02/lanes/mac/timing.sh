#!/bin/bash
# timing.sh ROUNDS [FILE] [names..]: times on the Mac and prints the table; raw lines in results/time$OUT.raw, the table in results/time$OUT.txt.
cd "$(dirname "$0")/.."; mac/sync.sh tr set mac; R=$1; F=${2:-set/set.jl}; shift 2; mkdir -p results
N=${*:-$(grep -E '^module ' $F | awk '{print $2}' | grep -v -E '^(LoopSet|LoopSealed|Inputs)$' | tr '\n' ' ')}
mac/on.sh "SIZES=${SIZES:-4096,65536} BUDGET=${BUDGET:-0.06} PARTS=${PARTS:-3} bash mac/time.sh $F $R $N" > results/time$OUT.raw; python3 mac/table.py < results/time$OUT.raw | tee results/time$OUT.txt
