#!/bin/bash
# Formats the specs and proofs with AnTT's own formatter, which wants a project file to find the operators' modules.
cd "$(dirname "$0")" && . ./common.sh; W=.state/fmt; rm -rf $W; mkdir -p $W/src; cp -r specs proofs $W/src/
echo "{\"name\": \"running\", \"mounts\": {\"std\": \"$RATTLE_SOURCE/antt/lib\", \"native\": \"$RATTLE_SOURCE/antt/lib/native\"}}" > $W/antt-project.json
"$(dirname "$RATTLE")/antt" fmt "$@" $W/src/*/*.antt && for d in specs proofs; do cp $W/src/$d/*.antt $d/; done
