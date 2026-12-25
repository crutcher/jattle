#!/bin/bash
# While working: the open goals, with no verdict. trial.sh [--only PREFIX]
cd "$(dirname "$0")" && . ./common.sh && mkdir -p .state
files --spec specs; files --antt proofs
export ANTT_CACHE_DIR=$PWD/.state/cache
nice -n 19 "$RATTLE" theorem --threads "$THREADS" "$@" --untracked --trial --output .state/trial --crate-name running \
  "${LOGIC[@]}" "${CRATE[@]}" src/lib.rt 2>&1 | sed 's/\x1b\[[0-9;]*m//g'
