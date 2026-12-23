#!/bin/bash
# Drift run (RFC 08, experiment piece 3): runs every conformance program whose expectation
# tests/conformance/regenerate.sh writes, under the Julia command given, normalised as regenerate.sh
# normalises (at 7f00e9a), and prints one line for each expectation that differs:
#
#   reviews/08/drift.sh LABEL JULIA-COMMAND...
#   e.g. reviews/08/drift.sh rc1-min ~/.juliaup/bin/julia +1.14.0-rc1 --compile=min
#
# Unlike the research probe (research/probes/fidelity/drift.sh), it also covers lex/ (tokens) and
# parse/ (tree and green), 328 of the 434 programs, which is where #366 moved most. Each kind of
# program is normalised exactly as regenerate.sh does it; the comparison is byte for byte.
# Outputs go to $OUT/LABEL (default ./drift-out/LABEL): each program's raw stdout and stderr, the
# normalised text, and `differ.txt`, the sorted list. JOBS (default 4) programs run at once.
set -u
here=$(cd "$(dirname "$0")" && pwd)
C=${CONFORMANCE:-$(git -C "$here" rev-parse --show-toplevel)/tests/conformance}
label=${1:?usage: drift.sh LABEL JULIA-COMMAND...}; shift
[ $# -gt 0 ] || { echo "usage: drift.sh LABEL JULIA-COMMAND..." >&2; exit 2; }
out=${OUT:-$PWD/drift-out}/$label
mkdir -p "$out"
printf '%q ' "$@" > "$out/command.txt"

one() {  # one KIND SOURCE: writes $out/NAME.result, holding the names of differing expectations
  kind=$1 src=$2
  rel=${src#$C/}; name=${rel%.jl}; name=${name//\//.}; o=$out/$name
  : > "$o.result"
  case $kind in
    lex)
      timeout 120 "${JULIA[@]}" --startup-file=no "$C/tools/tokens.jl" "$src" > "$o.tokens" 2> "$o.err"
      cmp -s "$o.tokens" "${src%.jl}.tokens" || echo "$name.tokens" >> "$o.result" ;;
    parse)
      timeout 120 "${JULIA[@]}" --startup-file=no "$C/tools/tree.jl" "$src" > "$o.tree" 2> "$o.err"
      cmp -s "$o.tree" "${src%.jl}.tree" || echo "$name.tree" >> "$o.result"
      timeout 120 "${JULIA[@]}" --startup-file=no "$C/tools/green.jl" "$src" > "$o.green" 2>> "$o.err"
      cmp -s "$o.green" "${src%.jl}.green" || echo "$name.green" >> "$o.result" ;;
    run)
      timeout 120 "${JULIA[@]}" --startup-file=no "$src" > "$o.out" 2> "$o.err"; st=$?
      s=ok; [ $st = 0 ] || s=$(sed -n 's/^ERROR: \(LoadError: \)\{0,1\}//p' "$o.err" | head -1)
      w=$(sed -n -e '/^┌ Warning: /p' -e 's/^└ @ .*:\([0-9]*\)$/└ @ FILE:\1/p' "$o.err")
      { echo "$s"; [ -z "$w" ] || echo "$w"; cat "$o.out"; } > "$o.norm"
      cmp -s "$o.norm" "${src%.jl}.out" || echo "$name.out" >> "$o.result" ;;
    syntax_errors|reports)
      timeout 120 "${JULIA[@]}" --startup-file=no "$src" > "$o.out" 2> "$o.err"
      sed -e "s#$src#FILE#g" -e "s#${src/#$HOME/\~}#FILE#g" "$o.err" \
        | { if [ "$kind" = reports ]; then
              sed -e '/^Stacktrace:$/,/^in expression starting at /{/^in expression starting at /!d}'
            else cat; fi; } > "$o.norm"
      cmp -s "$o.norm" "${src%.jl}.err" || echo "$name.err" >> "$o.result" ;;
  esac
}
export -f one
export C out
JULIA_STR=$(printf '%q ' "$@")
export JULIA_STR

{
  for f in "$C"/lex/*.jl; do echo "lex $f"; done
  find "$C/parse" -name '*.jl' | LC_ALL=C sort | while read -r f; do echo "parse $f"; done
  for d in run syntax_errors reports; do for f in "$C/$d"/*.jl; do echo "$d $f"; done; done
} | xargs -P "${JOBS:-4}" -L 1 bash -c 'eval "JULIA=($JULIA_STR)"; one "$0" "$1"'

cat "$out"/*.result | LC_ALL=C sort > "$out/differ.txt"
echo "$label: $(wc -l < "$out/differ.txt") expectations differ (of $(ls "$out"/*.result | wc -l) programs); list in $out/differ.txt"
