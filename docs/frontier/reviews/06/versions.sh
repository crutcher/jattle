#!/bin/bash
# Follow-up item 2: run.jl, random_cases.jl and builtin_rows.jl under each Julia, one at a time, into
# versions/LABEL/. Then `julia +1.14.0-rc1 compare_versions.jl` writes versions/comparison.txt.
#
# Name each Julia by an environment variable; one left unset is skipped:
#   JULIA_1_12      e.g. a 1.12.6 binary
#   JULIA_RC1       defaults to juliaup's `julia +1.14.0-rc1`
#   JULIA_NIGHTLY   e.g. `julia +nightly-20261223` (the label is taken from NIGHTLY_LABEL, default nightly)
#   JULIA_PATCHED   a build of the 1.14 patches
# The drivers themselves run on rc1. Logs go to $TMPDIR (set it off a RAM /tmp for long runs).
set -u
cd "$(dirname "$0")"
D="$HOME/.juliaup/bin/julia +1.14.0-rc1 --startup-file=no"
LOG="${TMPDIR:-/tmp}"
declare -A J=(
  [1.12.6]="${JULIA_1_12:-}"
  [rc1]="${JULIA_RC1:-$HOME/.juliaup/bin/julia +1.14.0-rc1}"
  ["${NIGHTLY_LABEL:-nightly}"]="${JULIA_NIGHTLY:-}"
  [patched]="${JULIA_PATCHED:-}"
)
for L in "${!J[@]}"; do
  [ -n "${J[$L]}" ] || { echo "== $L: skipped (unset)"; continue; }
  echo "== $L $(date +%T)"
  mkdir -p "versions/$L"
  JULIA="${J[$L]}" $D run.jl "$L" > "$LOG/run_$L.log" 2>&1 || echo "run.jl $L failed"
  JULIA="${J[$L]}" $D random_cases.jl "$L" > "$LOG/random_$L.log" 2>&1 || echo "random_cases.jl $L failed"
  ${J[$L]} --startup-file=no builtin_rows.jl > "versions/$L/builtins_default.tsv" || echo "builtins default $L failed"
  ${J[$L]} --startup-file=no --compile=min builtin_rows.jl > "versions/$L/builtins_min.tsv" || echo "builtins min $L failed"
done
echo "== done $(date +%T)"
