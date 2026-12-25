#!/bin/bash
# time.sh FILE ROUNDS [names..]: runs on the Mac: times the loops, one process after another; set-up is done side by side. Prints the table.
F=$1; R=$2; shift 2; mkdir -p tmp; O=tmp/time.$$; rm -f $O*
[ -f mac/c/clock.dylib ] || cc -O2 -shared -o mac/c/clock.dylib mac/c/mac_clock.c
N=("$@"); P=${PARTS:-3}; k=0; touch TIMING
for r in $(seq $R); do for p in $(seq 0 $((P-1))); do
  mine=(); for i in "${!N[@]}"; do [ $((i % P)) = $p ] && mine+=("${N[$i]}"); done
  $JULIA --startup-file=no -t1 tr/time.jl $F $O $k "${mine[@]}" 2> tmp/time.err.$k & k=$((k+1))
done; done
for i in $(seq 1200); do [ "$(ls $O.ready.* 2>/dev/null | wc -l)" -ge $k ] && break; sleep 0.1; done
sleep 0.3; echo -n 0 > $O.turn; wait; rm -f TIMING; cat tmp/time.err.* | sort -u >&2; cat $O; rm -f $O* tmp/time.err.*
