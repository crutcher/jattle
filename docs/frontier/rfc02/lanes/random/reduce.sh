#!/bin/bash
# reduce.sh SECONDS GENERATOR:SEED ...: makes failing random loops smaller, all at the same time.
cd "$(dirname "$0")"; J=${JULIA:-/home/dev/.local/opt/julia-1.14.0-rc1/bin/julia}; T=$(mktemp -d); S=$1; shift
for x in "$@"; do timeout $((S + 60)) nice -n 19 $J --startup-file=no reduce.jl ${x%%:*} ${x#*:} $S > $T/$x 2>&1 & done; wait
for x in "$@"; do tail -n +$(grep -n "====" $T/$x | cut -d: -f1 | head -1 || echo 1) $T/$x 2>/dev/null | cut -c1-400; done; rm -r $T
