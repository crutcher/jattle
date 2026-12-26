#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
for samples in methods digits; do
  nice -n 19 "${JULIA:-$HOME/.local/opt/julia-1.14.0-rc1/bin/julia}" -O1 --startup-file=no --threads=1 -C x86-64 \
    ../definition/tools/export.jl --batch "$samples.jl" "${EVAL_WORK:?set EVAL_WORK to a work folder}"
done
# Keep the file and line in both detours comments, without the checkout path.
nice -n 19 sed -E -i \
  's#(-- the method detours, |^-- detours\(\) @ Main\.Export ).*/(definition/tools/export\.jl:[0-9]+)$#\1\2#' \
  "$EVAL_WORK"/{Methods,Digits}Image.antt
