#!/bin/bash
# ./check.sh     writes the project file with this machine's libraries, prints the definition, writes the proofs anew and checks all of it from nothing.
set -euo pipefail
cd "$(dirname "$0")"
rattle=$(cd "${RATTLE:-$(cd "$(git rev-parse --path-format=absolute --git-common-dir)/.." && pwd)/../rattle}" && pwd)
export ANTT=${ANTT:-$HOME/.local/share/rattle-toolchains/3237c149/antt} EVAL_WORK=${EVAL_WORK:-$(mktemp -d)}
printf '{"name": "safe", "mounts": {"julia": "%s", "std": "%s/antt/lib", "native": "%s/antt/lib/native", "text": "%s/antt/lib/native-text", "RattleIeee": "%s/rattle/logic/semantics/ieee", "RattleIntegers": "%s/rattle/logic/semantics/integers"}, "native-extensions": ["nat", "char", "string"]}\n' \
  "$(cd ../definition && pwd)" "$rattle" "$rattle" "$rattle" "$rattle" "$rattle" > antt-project.json
exec nice -n 19 bun check.ts
