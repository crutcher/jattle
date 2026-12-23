#!/bin/bash
# Runs every conformance program under two binaries and reports any difference in stdout, stderr or exit code.
a=$1; b=$2; dir=$3; n=0; diff=0
for f in "$dir"/*.jl; do
  n=$((n+1))
  oa=$(timeout 60 taskset -c 16-31 $a "$f" 2>&1; echo "rc=$?")
  ob=$(timeout 60 taskset -c 16-31 $b "$f" 2>&1; echo "rc=$?")
  if [ "$oa" != "$ob" ]; then diff=$((diff+1)); echo "DIFF $f"; fi
done
echo "$n programs, $diff differ"
