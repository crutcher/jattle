#!/usr/bin/env bash
# Runs Julia as the reference: the version in `tools/reference_julia` (#656), with the reference
# profile's command line from `tools/reference_julia_flags` (`-O1 --startup-file=no`, ADR 0008), from
# wherever it is called. juliaup's default `julia` outside this repository is another version, whose
# messages differ; a probe from the scratch directory once gave Julia 1.13's. Arguments go to `julia`
# after the profile's flags, so a flag given here overrides the profile's (`-O2`, for a comparison).
#
#     tools/shell/julia_probe.sh -e 'println(VERSION)'
#     tools/shell/julia_probe.sh /tmp/probe.jl
#     tools/shell/julia_probe.sh --command      the command it would run, one word a line (for scripts
#                                               that run Julia many times, as regenerate.sh does)
set -euo pipefail
root=$(cd "$(dirname "$0")/../.." && pwd)
want=$(cat "$root/tools/reference_julia")
read -r -a flags < "$root/tools/reference_julia_flags"
# `+VERSION` is for juliaup's launcher only. The reference's own binary, first on the path, takes it for a file.
version() { "$@" --startup-file=no -e 'print(VERSION)' 2> /dev/null || true; }
run=(julia)
[ "$(version julia)" = "$want" ] || run=(julia "+$want")
got=$(version "${run[@]}")
[ "$got" = "$want" ] || { echo "error: the reference is Julia $want, and ${run[*]} gives ${got:-an error}" >&2; exit 1; }
if [ "${1:-}" = "--command" ]; then
  printf '%s\n' "${run[@]}" "${flags[@]}"
  exit 0
fi
exec "${run[@]}" "${flags[@]}" "$@"
