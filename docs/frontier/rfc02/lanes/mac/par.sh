#!/bin/bash
# par.sh FILE NAMES..: runs on the Mac: check.jl for each name, eight at a time, each with a time limit.
F=$1; shift
one() { perl -e 'alarm shift; exec @ARGV' "${LIMIT:-50}" nice "$JULIA" --startup-file=no tr/check.jl "$1" "$2" > "tmp/check.$2" 2>&1; [ -s "tmp/check.$2" ] || echo "$2 nothing" > "tmp/check.$2"; }
export -f one
printf '%s\n' "$@" | xargs -P 8 -I{} bash -c "one $F {}"
for n in "$@"; do head -"${H:-12}" "tmp/check.$n" | cut -c1-"${W:-300}"; done
