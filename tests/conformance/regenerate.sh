#!/bin/bash
# Rewrites the expected output of the conformance tests from the reference Julia.
# Run it from any folder, with `julia` on the path. The tests themselves need no Julia.

set -euo pipefail
cd "$(dirname "$0")"

reference=$(cat ../../tools/reference_julia)
found=$(julia --startup-file=no -e 'print(VERSION)')
[ "$found" = "$reference" ] || { echo "error: the reference is Julia $reference, and this is $found" >&2; exit 1; }

for source in lex/*.jl; do
  julia --startup-file=no tools/tokens.jl "$source" > "${source%.jl}.tokens"
done

# The expected tokens in fixed/ are written by hand: Julia gets them wrong (ADR 0001). Once Julia gives
# them too, the bug is fixed upstream, and its case can be closed.
for source in fixed/*.jl; do
  if julia --startup-file=no tools/tokens.jl "$source" | cmp -s - "${source%.jl}.tokens"; then
    echo "note: Julia $reference now agrees on $source: close its ADR 0001 case" >&2
  fi
done

find parse -name '*.jl' | LC_ALL=C sort | while read -r source; do
  julia --startup-file=no tools/tree.jl "$source" > "${source%.jl}.tree"
  julia --startup-file=no tools/green.jl "$source" > "${source%.jl}.green"
done

# Each program's run: its status (`ok`, or the exception's name: `DivideError`, `ParseError`, ...) on
# the first line, then what it printed, as `julia FILE` gives them.
for source in run/*.jl; do
  out=$(mktemp)
  err=$(mktemp)
  if julia --startup-file=no "$source" > "$out" 2> "$err"; then
    status=ok
  else
    status=$(sed -n 's/^ERROR: \(LoadError: \)\{0,1\}\([A-Za-z]*\).*/\2/p' "$err" | head -1)
  fi
  { echo "$status"; cat "$out"; } > "${source%.jl}.out"
  rm -f "$out" "$err"
done
