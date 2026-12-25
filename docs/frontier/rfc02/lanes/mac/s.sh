#!/bin/bash
# s.sh NAME [piece]: shows a loop's program. Environment: NODES, FORCE, TRACE, SET (set/set.jl).
cd "$(dirname "$0")/.."; mac/sync.sh tr; mac/on.sh "${NODES:+NODES=1} ${FORCE:+FORCE=$FORCE} ${TRACE:+TRACE=1} nice \$JULIA --startup-file=no tr/show.jl ${SET:-set/set.jl} $* 2>&1 | cut -c1-${W:-260} | head -${H:-150}"
