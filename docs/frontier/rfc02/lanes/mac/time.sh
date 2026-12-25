#!/bin/bash
# time.sh FILE ROUNDS names..: runs on the Mac. Times the loops: set-up is done side by side, the timing by one process after another.
F=$1; R=$2; shift 2; mkdir -p tmp; O=tmp/time.$$; rm -f $O*; N=("$@"); P=${PARTS:-3}; [ $P -gt ${#N[@]} ] && P=${#N[@]}
[ -f mac/c/clock.dylib ] || cc -O2 -shared -o mac/c/clock.dylib mac/c/mac_clock.c
touch TIMING; pids=(); trap 'rm -f TIMING; kill "${pids[@]}" 2>/dev/null' EXIT
for r in $(seq $R); do for p in $(seq 0 $((P-1))); do
  mine=(); for i in "${!N[@]}"; do [ $((i % P)) = $p ] && mine+=("${N[$i]}"); done; k=${#pids[@]}
  perl -e 'alarm shift; exec @ARGV' ${LIMIT:-170} "$JULIA" --startup-file=no -t1 tr/time.jl $F $O $k "${mine[@]}" 2> $O.err.$k & pids+=($!)
done; done
for k in "${!pids[@]}"; do while [ ! -f $O.ready.$k ] && kill -0 ${pids[$k]} 2>/dev/null; do sleep 0.1; done; done
sleep 0.3; for k in "${!pids[@]}"; do echo $k > $O.turn; wait ${pids[$k]} || echo "# process $k ended with $?"; done
cat $O.err.* | sort -u >&2; cat $O; rm -f $O*
