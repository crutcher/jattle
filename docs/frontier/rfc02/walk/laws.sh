#!/bin/bash
# The walker's laws at random points of every conformance program, by six processes at once.
#   docs/frontier/rfc02/walk/laws.sh [SEED [POINTS [FUEL [DIR]]]]     (DIR: other programs than the conformance ones)
# Build //crates/verne/walk:walk_unproved first. Fails if a law is broken.
set -uo pipefail
cd "$(dirname "$0")/../../../.."
seed=${1:-1} points=${2:-6} fuel=${3:-}
walk=$PWD/bazel-bin/crates/verne/walk/walk_unproved
dir=$(mktemp -d)
trap 'rm -r "$dir"' EXIT
if [ -n "${4:-}" ]; then ls "$4"/*.jl; else ls tests/conformance/run/*.jl docs/frontier/rfc02/walk/*.jl; fi > "$dir/all"
split -n r/6 "$dir/all" "$dir/part."
for p in "$dir"/part.??; do
  # shellcheck disable=SC2046
  (nice -n 19 "$walk" ${fuel:+--fuel "$fuel"} --laws "$seed" "$points" $(cat "$p") > "$p.out" 2>&1; echo "exit $?" >> "$p.out") &
done
wait
grep -h 'BROKEN\|at clock\|same the second' "$dir"/part.??.out
awk '/^programs/ { p += $2; s += $NF } END { printf "programs %d, points left out %d\n", p, s }' "$dir"/part.??.out
sed -n 's/^tried \([0-9]*\) broken \([0-9]*\) | /\1\t\2\t/p' "$dir"/part.??.out |
  awk -F'\t' '{ t[$3] += $1; b[$3] += $2 } END { for (k in t) printf "%7d tried %4d broken  %s\n", t[k], b[k], k }' | sort -k5
grep -h '^statements' "$dir"/part.??.out | awk -F'[ ,]+' '{ a += $5; b += $7; c += $9 } END { printf "statements with lines and scopes %d, lines alone %d, one line for all %d\n", a, b, c }'
# 0: every process ended with 0.
! grep -hx 'exit [1-9][0-9]*' "$dir"/part.??.out
