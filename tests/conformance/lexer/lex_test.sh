#!/bin/bash
# Runs the lexer on each file of the corpus and compares its tokens with what Julia 1.13.5 gives, and
# on each file of fixed/ with the tokens written by hand where Jattle fixes a bug in Julia (ADR 0001).
#   lex_test.sh LEXER COMPARE_PY TOKEN_RT
set -euo pipefail
lexer=$1 compare=$2 token_rt=$3
failed=0
for source in tests/conformance/lex/*.jl tests/conformance/fixed/*.jl; do
  "$lexer" < "$source" | python3 "$compare" "$token_rt" "${source%.jl}.tokens" || failed=1
done
exit $failed
