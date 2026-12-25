#!/bin/bash
# Builds and runs run/main.rt with the crate, without proofs.
cd "$(dirname "$0")" && . ./common.sh && mkdir -p .state
lib() { local l=$1; shift; echo "$l=$RATTLE_OUT/library/$l/$l.rti$(printf ',%s' "$@")"; }
nice -n 19 "$RATTLE" build --unproved -O3 --threads "$THREADS" --crate-name main --output .state/run \
  --library-crates core,access,os,global,heap,alloc,std "core=$RATTLE_OUT/library/core/core.rti" "$(lib access core)" "$(lib os core)" "$(lib global core access os)" \
  "$(lib heap core access os global)" "$(lib alloc core access os global heap)" "$(lib std core access os global heap alloc)" \
  "running=src/lib.rt,core,std" "main=run/main.rt,core,std,running" && nice -n 19 .state/run
