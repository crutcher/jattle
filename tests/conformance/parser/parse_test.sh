#!/bin/bash
# Runs the parser on each file of the parse corpus and compares its green tree with what Julia 1.13.5
# gives (the .green beside it). The files of known_differences.txt have to differ, and the others to
# agree. A difference is reported through expect's matchers, as a unit test's failure is.
#   parse_test.sh CHECK KNOWN_DIFFERENCES
set -euo pipefail
check=$1 known_list=$2
known=$(sed -e 's/#.*//' -e 's/[[:space:]]*$//' "$known_list" | grep -v '^$' || true)
agree=() differ=()
for source in tests/conformance/parse/*.jl tests/conformance/parse/*/*.jl; do
  if grep -qxF "$source" <<< "$known"; then
    differ+=("$source" "${source%.jl}.green")
  else
    agree+=("$source" "${source%.jl}.green")
  fi
done
"$check" "${agree[@]}" --known "${differ[@]}"
