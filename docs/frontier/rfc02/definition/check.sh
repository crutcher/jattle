#!/bin/bash
# Checks the definition with AnTT. ./check.sh        everything, as `antt check src`
#                                  ./check.sh ARGS   any other antt command, such as: ./check.sh check --allow-holes src/Step.antt
# It needs Rattle's checkout (docs/TOOLCHAIN.md): beside the main checkout of this repository, or where RATTLE says.
set -euo pipefail
cd "$(dirname "$0")"
main=$(cd "$(git rev-parse --path-format=absolute --git-common-dir)/.." && pwd)
rattle=${RATTLE:-$main/../rattle}
antt=${ANTT:-}
for a in "$HOME"/.local/share/rattle-toolchains/3237c149/antt "$rattle"/antt/target/release/antt; do
  if [ -z "$antt" ] && [ -x "$a" ]; then antt=$a; fi
done
[ -n "$antt" ] || { echo "no antt found: build it in $rattle/antt, or set ANTT" >&2; exit 2; }
lib=$(cd "$rattle/antt/lib" && pwd)
logic=$(cd "$rattle/rattle/logic/semantics" && pwd)
printf '{"name": "julia", "mounts": {"std": "%s", "native": "%s/native", "text": "%s/native-text", "RattleIeee": "%s/ieee", "RattleIntegers": "%s/integers"}, "native-extensions": ["nat", "char", "string"]}\n' \
  "$lib" "$lib" "$lib" "$logic" "$logic" > antt-project.json
# The cache is AnTT's own, ~/.cache/antt, one for all checkouts: it is safe with several runs at once. To check from nothing: ./check.sh check --no-cache src
[ $# -gt 0 ] || set -- check src
exec nice -n 19 "$antt" "$@"
