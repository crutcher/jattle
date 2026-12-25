#!/bin/bash
# gdb sampling profiler: $1 = program file
B=$(git rev-parse --show-toplevel)/bazel-bin/crates/verne/cli/verne/verne
( for i in $(seq 1 2000); do sleep 0.03; p=$(pgrep -n -f "verne $1\$") || continue; [ "$(cat /proc/$p/comm)" = gdb ] && continue; kill -INT $p 2>/dev/null; done ) & K=$!
timeout 90 nice -n 19 taskset -c 16-31 gdb -batch -nx -ex run -ex 'set pagination off' -x loop.gdb --args $B $1 > $1.samples 2>&1
kill $K 2>/dev/null
