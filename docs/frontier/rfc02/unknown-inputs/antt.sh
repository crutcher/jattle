#!/bin/bash
# ./antt.sh check src     runs AnTT here and says how long it took and how much memory. It writes the project file first; the other scripts need it.
set -euo pipefail
cd "$(dirname "$0")"
rattle=${RATTLE:-$(cd "$(git rev-parse --path-format=absolute --git-common-dir)/.." && pwd)/../rattle}
lib=$(cd "$rattle/antt/lib" && pwd); logic=$(cd "$rattle/rattle/logic/semantics" && pwd); definition=$(cd ../definition && pwd)
printf '{"name": "unknown", "mounts": {"julia": "%s", "std": "%s", "native": "%s/native", "text": "%s/native-text", "RattleIeee": "%s/ieee", "RattleIntegers": "%s/integers"}, "native-extensions": ["nat", "char", "string"]}\n' \
  "$definition" "$lib" "$lib" "$lib" "$logic" "$logic" > antt-project.json
exec /usr/bin/time -f '%e s, %M KB' nice -n 19 "${ANTT:-$HOME/.local/share/rattle-toolchains/3237c149/antt}" "$@"
