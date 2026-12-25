#!/bin/bash
# Checks everything from the sources: the model, the code's contracts, their proofs and the theorem's typing; then that planted faults, a hole
# and an axiom are refused; then, which is a test and no proof, the code against scalar code. Three minutes on a busy machine.
cd "$(dirname "$0")" && set -e -o pipefail; rm -rf .state
echo "== the proof"; ./prove.sh
if grep -rnE '(^|[ (])\?[a-z]*([ )]|$)|\baxiom\b|proved = False|unproved' specs proofs src; then echo "a hole or an axiom?"; exit 1; fi
echo "== planted faults"; ./plants.sh
echo "== against scalar code"; ./compare.sh
echo "all passed"
