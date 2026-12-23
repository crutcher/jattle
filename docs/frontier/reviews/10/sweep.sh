#!/bin/bash
# The many-functions sweep (follow-up): per-call cost against the number of functions defined.
# Usage: sweep.sh BINDIR PROGDIR ROUNDS, with probes/gen.py's sw_K_N.jl in PROGDIR and verne-LABEL in BINDIR.
# Without the bound fix (base, o3-reorder) the 40,000-call programs would take minutes, so those run N = 0
# and 4000. One line per run: label K N user sys wall first-output.
B=$1; P=$2; ROUNDS=$3
T=$(mktemp); O=$(mktemp)
echo "# start $(uptime)"
for r in $(seq 1 $ROUNDS); do
  for lab in base o3-reorder o3-hoist o3-index2; do
    case $lab in base|o3-reorder) NS="0 4000";; *) NS="0 4000 40000";; esac
    for K in 0 125 250 500 1000 2000; do
      for N in $NS; do
        /usr/bin/time -o $T -f "%U %S %e" nice -n 19 taskset -c 16-31 $B/verne-$lab $P/sw_${K}_${N}.jl > $O 2>&1
        echo "$lab $K $N $(tail -1 $T) $(head -1 $O | head -c 20)"
      done
    done
  done
done
echo "# end $(uptime)"
rm -f $T $O
