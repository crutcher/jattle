#!/bin/bash
# AnTT on this folder: ./run.sh check src, ./run.sh check --allow-holes src/Mod.antt
# RATTLE is a checkout of Rattle (for AnTT's library), ANTT the checker's binary.
here=$(cd "$(dirname "$0")" && pwd); cd "$here"
lib=${RATTLE:-$HOME/src/crutcher/rattle}/antt/lib
[ -f antt-project.json ] || echo "{\"name\": \"base\", \"mounts\": {\"std\": \"$lib\", \"native\": \"$lib/native\"}, \"native-extensions\": [\"nat\"]}" > antt-project.json
export ANTT_CACHE_DIR=${ANTT_CACHE_DIR:-$here/.cache}; mkdir -p "$ANTT_CACHE_DIR"
exec nice -n 19 "${ANTT:-$HOME/.local/share/rattle-toolchains/3237c149/antt}" "$@"
