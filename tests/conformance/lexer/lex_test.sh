#!/bin/bash
# Runs the lexer on each file of the corpus and compares its tokens with what Julia 1.13.5 gives, and
# on each file of fixed/ with the tokens written by hand where Jattle fixes a bug in Julia (ADR 0001).
# A difference is reported through expect's matchers, as a unit test's failure is.
#   lex_test.sh CHECK
set -euo pipefail
check=$1
pairs=()
for source in tests/conformance/lex/*.jl tests/conformance/fixed/*.jl; do
  pairs+=("$source" "${source%.jl}.tokens")
done
"$check" "${pairs[@]}"
