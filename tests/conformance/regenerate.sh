#!/bin/bash
# Rewrites the expected output of the conformance tests from the reference Julia.
# Run it from any folder, with `julia` on the path. The tests themselves need no Julia.

set -euo pipefail
cd "$(dirname "$0")"

reference=1.13.5
found=$(julia --startup-file=no -e 'print(VERSION)')
[ "$found" = "$reference" ] || { echo "error: the reference is Julia $reference, and this is $found" >&2; exit 1; }

for source in lex/*.jl; do
  julia --startup-file=no tools/tokens.jl "$source" > "${source%.jl}.tokens"
done

find parse -name '*.jl' | LC_ALL=C sort | while read -r source; do
  julia --startup-file=no tools/tree.jl "$source" > "${source%.jl}.tree"
done
