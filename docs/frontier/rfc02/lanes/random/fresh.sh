#!/bin/bash
# fresh.sh FIRST SECONDS [PROCESSES]: random loops from seed FIRST on, by all three generators. Counts, and lists what isn't the same.
cd "$(dirname "$0")"; J=${JULIA:-/home/dev/.local/opt/julia-1.14.0-rc1/bin/julia}; T=$(mktemp -d); N=${3:-6}
for ((p = 0; p < N; p++)); do nice -n 19 $J --startup-file=no rnd.jl $((p % 3 + 1)) $(($1 + p)) $N $2 > $T/$((p % 3 + 1)).$p 2>&1 & done; wait
cat $T/* | grep "^SEED" | awk '{print $3}' | sort | uniq -c
for f in $T/*; do g=$(basename $f | cut -d. -f1); grep "^SEED" $f | grep -v " same \| nanbits \| no \| gives " | sed "s/^SEED/$g/"; tail -1 $f | grep -q "^END" || echo "$g ended early after $(grep -c '^SEED' $f): $(tail -1 $f | cut -c1-150)"; done; rm -r $T
