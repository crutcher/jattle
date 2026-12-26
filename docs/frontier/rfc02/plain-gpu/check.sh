#!/bin/bash
# Keep generated mounts out of both sibling projects.
set -euo pipefail
cd "$(dirname "$0")"
rattle=${RATTLE:-$HOME/src/crutcher/rattle}
antt=${ANTT:-$HOME/.local/share/rattle-toolchains/3237c149/antt}
lib="$rattle/antt/lib"
logic="$rattle/rattle/logic/semantics"
work=$(mktemp -d "${EVAL_WORK:?set EVAL_WORK to a scratch directory}/proof.XXXXXXXX")
trap 'rm -rf -- "$work"' EXIT
project() {
    mkdir "$work/$1"
    cp -R "$2/src" "$work/$1/src"
    cat > "$work/$1/antt-project.json" <<JSON
{"name":"$1","mounts":{
  $3
  "std":"$lib", "native":"$lib/native", "text":"$lib/native-text",
  "RattleIeee":"$logic/ieee", "RattleIntegers":"$logic/integers"
},"native-extensions":["nat","char","string"]}
JSON
}
project julia "$PWD/../definition" ''
project unknown "$PWD/../unknown-inputs" '"julia":"../julia",'
project gpu "$PWD" '"julia":"../julia","unknown":"../unknown",'
cd "$work/gpu"
"$antt" check --no-cache -j 2 --process-memory 4GiB src
