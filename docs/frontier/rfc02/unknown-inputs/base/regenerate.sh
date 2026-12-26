#!/bin/bash
# Run from any directory with EVAL_WORK pointing to a scratch directory.
set -euo pipefail
cd "$(dirname "$0")/.."
julia=${JULIA:-"$HOME/.local/opt/julia-1.14.0-rc1/bin/julia"}
: "${EVAL_WORK:?scratch directory for the export}"
flags=(-O1 --startup-file=no --threads=1 -C x86-64)
nice -n 19 "$julia" "${flags[@]}" ../definition/tools/export.jl --batch base/gcd.jl "$EVAL_WORK"
# Only two comments about the exporter's own detours() contain a local path.
sed -E '/-- .*detours/ s@(~?/)[^ ]*/definition/tools/export\.jl@definition/tools/export.jl@' \
    "$EVAL_WORK/GcdImage.antt" >src/BaseImage.antt
nice -n 19 ./antt.sh check -j 2 --process-memory 4GiB src/BaseScan.antt
for method in _gcd gcd lcm isqrt; do
    nice -n 19 bun base/flatten.ts "$method"
done
nice -n 19 ./antt.sh check --no-cache -j 2 --process-memory 4GiB src
nice -n 19 "$julia" "${flags[@]}" base/check.jl
