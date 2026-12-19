#!/bin/bash
# Runs the lexer on each file of the corpus and compares its tokens with what Julia 1.13.5 gives.
#   lex_test.sh LEXER COMPARE_PY TOKEN_RT
set -euo pipefail
lexer=$1 compare=$2 token_rt=$3
failed=0
for source in tests/conformance/lex/*.jl; do
  "$lexer" < "$source" | python3 "$compare" "$token_rt" "${source%.jl}.tokens" || failed=1
done
exit $failed
