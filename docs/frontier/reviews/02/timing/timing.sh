#!/bin/bash
# timing.sh RUNS PROGRAM BIN... : wall seconds and max RSS (KB) per run, interleaved across binaries.
# Copy each binary from bazel-bin/docs/frontier/reviews/02/verne_{big,small}/ into bin/ under its name first
# (the review timed verne_*_unproved, the follow-up the proved verne_*).
cd "$(dirname "$0")" && mkdir -p bin
runs=$1; prog=$2; shift 2
echo "# $(date -Is) $prog; uptime: $(uptime)"
for r in $(seq 1 $runs); do
  for b in "$@"; do
    /usr/bin/time -o stat.txt -f "%e %U %M" taskset -c 31 bin/$b $prog > last.out 2>&1; code=$?
    echo "$b run$r secs_kb $(tail -1 stat.txt) exit $code out $(head -c 50 last.out | tr '\n' ' ')"
  done
done
echo "# end uptime: $(uptime)"
