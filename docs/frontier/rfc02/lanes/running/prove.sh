#!/bin/bash
# The verdict on this crate, from its sources: its contracts, its theorem, and that the theorem's code is well typed. No cache.
cd "$(dirname "$0")" && . ./common.sh && set -e; model; rm -rf .state/proof; mkdir -p .state/proof; S=.state/proof
step() { nice -n 19 "$RATTLE" "$@" 2>&1 | sed 's/\x1b\[[0-9;]*m//g'; return "${PIPESTATUS[0]}"; }
BASE=("${CRATE[@]}"); for l in "${BELOW[@]}"; do ALL+=(--contracts "$RATTLE_OUT/library/$l/$l.contracts"); done
files --antt specs
step contracts --library-crates "$(IFS=,; echo "${BELOW[*]}")" --threads "$THREADS" --output $S/running.contracts --crate-name running "${LOGIC[@]}" "${CRATE[@]}" src/lib.rt
CRATE=("${BASE[@]}"); files --antt proofs
step theorem --threads "$THREADS" --output $S/running.theorem --crate-name running "${LOGIC[@]}" "${CRATE[@]}" --contracts $S/running.contracts src/lib.rt
step typing --crate-name running --threads "$THREADS" --output $S/running.typing "${LOGIC[@]}" "${ALL[@]}" --contracts $S/running.contracts $S/running.theorem
echo "proved: contracts, theorem and typing of the crate ($(du -h $S/running.typing | cut -f1))"
