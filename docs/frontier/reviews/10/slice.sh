#!/bin/bash
# Stage-1 follow-up: interleaved rounds of the slice-A-shaped programs (probes/slice_a.py) under several
# binaries. Usage: LABS="base o3-hoist ..." slice.sh BINDIR PROGDIR ROUNDS PROGRAM...  (PROGRAM without .jl;
# BINDIR holds verne-LABEL for each label). One line per run: label program user sys wall.
B=$1; P=$2; ROUNDS=$3; shift 3
T=$(mktemp)
echo "# start $(uptime)"
for r in $(seq 1 $ROUNDS); do
  for lab in $LABS; do
    for f in "$@"; do
      /usr/bin/time -o $T -f "%U %S %e" nice -n 19 taskset -c 16-31 $B/verne-$lab $P/$f.jl >/dev/null 2>&1
      echo "$lab $f $(tail -1 $T)"
    done
  done
done
echo "# end $(uptime)"
rm -f $T
