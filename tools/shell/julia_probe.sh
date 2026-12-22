#!/usr/bin/env bash
# Runs Julia as the reference, `tools/reference_julia`, wherever it is called from (#656). juliaup's
# default `julia` outside this repository is another version, whose messages differ; a probe from
# the scratch directory once gave Julia 1.13's. Arguments go to `julia` as they are.
#
#     tools/shell/julia_probe.sh -e 'println(VERSION)'
#     tools/shell/julia_probe.sh /tmp/probe.jl
set -euo pipefail
root=$(cd "$(dirname "$0")/../.." && pwd)
want=$(cat "$root/tools/reference_julia")
got=$(julia "+$want" --startup-file=no -e 'print(VERSION)')
[ "$got" = "$want" ] || { echo "error: the reference is Julia $want, and juliaup gives $got" >&2; exit 1; }
exec julia "+$want" --startup-file=no "$@"
