#!/bin/bash
# Takes a prover's file in: ./take.sh FOLDER NAME name. The frozen files must be untouched, and it must check from nothing here
here=$(cd "$(dirname "$0")" && pwd); cd "$here"
for f in Words Kernel Image Run Statements; do cmp -s "$1/src/$f.antt" "src/$f.antt" || echo "CHANGED $f"; done
cp "$1/src/$2.antt" src/; grep -q "mod $2\$" src/Lib.antt || echo "pub mod $2" >> src/Lib.antt
grep -n 'axiom\|?[a-z]\|{!' "src/$2.antt" | head; grep -n "^\(pub \)\?$3_right" "src/$2.antt"
timeout 110 ./run.sh check --no-cache "src/$2.antt" 2>&1 | grep -v warning | cut -c1-170 | tail -3; echo "exit ${PIPESTATUS[0]}"; wc -l "src/$2.antt"
