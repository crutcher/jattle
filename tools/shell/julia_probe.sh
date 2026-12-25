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
#                                               that run Julia many times, as regenerate.sh does); its
#                                               binary by absolute path, the same from any folder
#     tools/shell/julia_probe.sh --bindir       the directory of the reference's own binary, for a
#                                               script that must have plain `julia` be the reference:
#                                               PATH=$(tools/shell/julia_probe.sh --bindir):$PATH
#
# This is the one finder of the reference Julia (#1772): presubmit.sh and doctor.sh ask it, and the
# Python and TypeScript toolkits name it when the `julia` they would run isn't the reference. It
# tries, in order: `$JULIA`; `julia` on the path; either as juliaup's launcher, given `+VERSION`;
# juliaup's launcher where juliaup puts it (`~/.juliaup/bin`), for a shell whose PATH lacks it; and
# juliaup's own copy of the version (`$JULIAUP_DEPOT_PATH` or `~/.julia`, under `juliaup/`).
#
# `VERNE_REFERENCE_JULIA=VERSION` stands in for `tools/reference_julia`'s version, for one command:
# tools/shell/drift.sh sets it, with `JULIA` naming that version's binary, to run the conformance
# tools under the next Julia on purpose (#1542). Nothing else should set it.
set -euo pipefail
root=$(cd "$(dirname "$0")/../.." && pwd)
want=${VERNE_REFERENCE_JULIA:-$(cat "$root/tools/reference_julia")}
read -r -a flags < "$root/tools/reference_julia_flags"
# The caller's environment mustn't change the answer. The first of these makes Julia lower with flisp,
# whose messages differ; the others change which packages `using` finds (`--project` still works).
unset JULIA_USE_FLISP_LOWERING JULIA_PROJECT JULIA_LOAD_PATH
# `+VERSION` is for juliaup's launcher only. The reference's own binary, first on the path, takes it for a file.
version() { "$@" --startup-file=no -e 'print(VERSION)' 2> /dev/null || true; }
run=()
tried=""
try() {
  [ ${#run[@]} -eq 0 ] || return 0
  local got
  got=$(version "$@")
  if [ "$got" = "$want" ]; then
    run=("$@")
  else
    [ -n "$got" ] && got="Julia $got" || got="no run"
    tried="$tried
  $*: $got"
  fi
}
first=${JULIA:-julia}
try "$first"
try "$first" "+$want"
launcher="${JULIAUP_HOME:-$HOME/.juliaup}/bin/julia"
[ -x "$launcher" ] && try "$launcher" "+$want"
for own in "${JULIAUP_DEPOT_PATH:-$HOME/.julia}"/juliaup/julia-"$want"+*/bin/julia; do
  [ -x "$own" ] && try "$own"
done
[ ${#run[@]} -gt 0 ] || { echo "error: the reference is Julia $want (tools/reference_julia), and none of these is it:$tried" >&2; exit 1; }
# The reference's own binary, by its absolute path: `julia` names the reference only inside this
# repository (juliaup's directory override), so a command printed here and run from elsewhere would be
# another version (#1784: closure names from the scratchpad were 1.13's).
bindir=$("${run[@]}" --startup-file=no -e 'print(Sys.BINDIR)' 2> /dev/null || true)
[ -n "$bindir" ] && [ -x "$bindir/julia" ] && run=("$bindir/julia")
if [ "${1:-}" = "--command" ]; then
  printf '%s\n' "${run[@]}" "${flags[@]}"
  exit 0
fi
if [ "${1:-}" = "--bindir" ]; then
  dir=$("${run[@]}" --startup-file=no -e 'print(Sys.BINDIR)')
  [ -x "$dir/julia" ] || { echo "error: ${run[*]} says its binary is in $dir, and no julia is there" >&2; exit 1; }
  printf '%s\n' "$dir"
  exit 0
fi
exec "${run[@]}" "${flags[@]}" "$@"
