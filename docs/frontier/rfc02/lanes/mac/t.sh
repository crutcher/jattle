#!/bin/bash
# t.sh FILE [names]: copies the translator over and checks loops there. Environment: ONLY, TRACE.
cd "$(dirname "$0")/.."; mac/sync.sh tr; mac/on.sh "ONLY=${ONLY:-nothing} TRACE=$TRACE nice \$JULIA --startup-file=no tr/check.jl $* 2>&1 | cut -c1-${W:-400} | head -${H:-60}"
