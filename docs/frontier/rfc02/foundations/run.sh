#!/bin/bash
# AnTT on this folder: ./run.sh check --no-cache src
# RATTLE is a checkout of Rattle (for AnTT's library), ANTT the checker's binary.
here=$(cd "$(dirname "$0")" && pwd); cd "$here" || exit 1
lib=${RATTLE:-$HOME/src/crutcher/rattle}/antt/lib
[ -f antt-project.json ] || echo "{\"name\": \"foundations\", \"mounts\": {\"std\": \"$lib\", \"native\": \"$lib/native\"}, \"native-extensions\": [\"nat\"]}" > antt-project.json
export ANTT_CACHE_DIR=${ANTT_CACHE_DIR:-$here/.cache}; mkdir -p "$ANTT_CACHE_DIR"
exec nice -n 19 "${ANTT:-antt}" "$@"
