#!/bin/bash
# Times verne binaries (and Julia) on RFC 10's perf kernels.
# Usage: bench.sh LABEL BINARY RUNS [program ...]
# Prints one line per run: label program run wall_s user_s sys_s maxrss_kb rc first-output-line.
# Every run is pinned to cores 16-31 at nice 19, as the review builds are (shared machine).
set -u
label=$1; bin=$2; runs=$3; shift 3
P=$(cd "$(dirname "$0")/../../research/probes/perf" && pwd)
progs=("$@")
[ ${#progs[@]} -eq 0 ] && progs=(r_nested_400.jl r_collatz_10000.jl r_fib_25.jl r_disp_30000.jl glob_alias.jl)
echo "# $label $(date -u +%FT%TZ) load: $(cut -d' ' -f1-3 /proc/loadavg)"
for r in $(seq 1 "$runs"); do
  for p in "${progs[@]}"; do
    f=$P/$p
    out=$( { /usr/bin/time -f "TIME %e %U %S %M" nice -n 19 taskset -c 16-31 $bin "$f" ; } 2>&1 )
    rc=$?
    t=$(echo "$out" | grep '^TIME' | tail -1 | cut -d' ' -f2-)
    first=$(echo "$out" | grep -v '^TIME' | grep -v 'Command exited' | head -1)
    echo "$label $p $r $t $rc $first"
  done
done
echo "# end $(date -u +%FT%TZ) load: $(cut -d' ' -f1-3 /proc/loadavg)"
