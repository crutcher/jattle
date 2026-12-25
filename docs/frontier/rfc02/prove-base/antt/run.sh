#!/bin/bash
# AnTT on this folder: ./run.sh check src, ./run.sh check --allow-holes src/Mod.antt
here=$(cd "$(dirname "$0")" && pwd); export ANTT_CACHE_DIR=${ANTT_CACHE_DIR:-$here/.cache}; mkdir -p "$ANTT_CACHE_DIR"; cd "$here"
exec nice -n 19 "${ANTT:-$HOME/.local/share/rattle-toolchains/3237c149/antt}" "$@"
