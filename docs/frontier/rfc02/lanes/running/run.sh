#!/bin/bash
# Checks everything from the sources: the model, the code's contracts, their proofs and the theorem's typing, and that no hole or axiom
# is left; then, which is a test and no proof, the code against scalar code.
cd "$(dirname "$0")" && set -e -o pipefail; rm -rf .state
echo "== the proof"; ./prove.sh
if grep -rnE '(^|[ (])\?[a-z]*([ )]|$)|\baxiom\b|proved = False|unproved' specs proofs src; then echo "a hole or an axiom?"; exit 1; fi
echo "== against scalar code"; ./compare.sh
echo "all passed"
