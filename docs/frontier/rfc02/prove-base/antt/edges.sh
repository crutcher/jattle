#!/bin/bash
# Checks antt/edges/Edges.antt (export/run.sh writes it): rc1's answers against the kernel, computed by the checker. About 10 s.
here=$(cd "$(dirname "$0")" && pwd); d=$here/.cache/edges; mkdir -p "$d/src"
for f in Words Kernel Image; do cp "$here/src/$f.antt" "$d/src/"; done; cp "$here/edges/Edges.antt" "$d/src/"
printf 'pub mod Words\npub mod Kernel\npub mod Image\npub mod Edges\n' > "$d/src/Lib.antt"
cp "$here/run.sh" "$d/run.sh"; exec "$d/run.sh" check --no-cache src/Edges.antt
