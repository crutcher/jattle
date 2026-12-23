#!/bin/bash
# gdb sampling profiler (perf is blocked here): interrupts BINARY every ~30 ms while it runs PROGRAM,
# and records every thread's backtrace. Usage: samp.sh BINARY PROGRAM OUT. Aggregate OUT with
# ../../research/probes/perf/agg.py. Based on research/probes/perf/samp.sh, with the binary as an argument.
B=$1; P=$2; OUT=$3
G=$(cd "$(dirname "$0")/../../research/probes/perf" && pwd)/loop.gdb
( for i in $(seq 1 4000); do sleep 0.03; p=$(pgrep -n -f "^$B $P\$") || continue; [ "$(cat /proc/$p/comm)" = gdb ] && continue; kill -INT $p 2>/dev/null; done ) & K=$!
timeout 300 nice -n 19 taskset -c 16-31 gdb -batch -nx -ex run -ex 'set pagination off' -x "$G" --args "$B" "$P" > "$OUT" 2>&1
kill $K 2>/dev/null
