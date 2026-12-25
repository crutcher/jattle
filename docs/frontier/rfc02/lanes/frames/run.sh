#!/bin/bash
# Checks the proofs: ./run.sh check src
# ANTT is the checker, ANTT_CORES the cores that it may use.
D="$(cd "$(dirname "$0")" && pwd)"
export ANTT_CACHE_DIR="$D/.cache"
mkdir -p "$ANTT_CACHE_DIR"
cd "$D" || exit 1
exec nice -n 19 taskset -c "${ANTT_CORES:-0-7}" "${ANTT:-/home/dev/.local/share/rattle-toolchains/3237c149/antt}" "$@"
