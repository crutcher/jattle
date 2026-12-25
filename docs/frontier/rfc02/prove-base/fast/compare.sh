#!/bin/bash
# The proved gcd beside rc1's own, on edge values and N random pairs (default 200000): ./compare.sh [N]
cd "$(dirname "$0")"; ./sync.sh; d=$(mktemp -d); trap 'rm -r "$d"' EXIT
nice -n 19 bazel build //docs/frontier/rfc02/prove-base/fast/driver:gcd_unproved 2>&1 | grep -E '^ERROR|error' ; bin=$(bazel info bazel-bin 2>/dev/null)/docs/frontier/rfc02/prove-base/fast/driver/gcd_unproved
${JULIA:-$HOME/.local/opt/julia-1.14.0-rc1/bin/julia} -O1 --startup-file=no -e '
using Random; Random.seed!(1); n = parse(Int, ARGS[1])
e = Int64[0, 1, -1, 2, -2, 3, 6, 12, -18, 2^62, -2^62, 3 << 61, typemax(Int), typemax(Int) - 1, typemin(Int), typemin(Int) + 1]
small() = rand(Int64) >> rand(0:63)
ps = [[(a, b) for a in e for b in e]; [(small(), small()) for _ in 1:n]; [(small(), rand(e)) for _ in 1:n÷10]]
h(x) = string(x % UInt64, base = 16)
open(ARGS[2] * "/in", "w") do io; for (a, b) in ps; println(io, h(a), " ", h(b)); end; end
open(ARGS[2] * "/julia", "w") do io; for (a, b) in ps; println(io, try h(gcd(a, b)) catch x; nameof(typeof(x)) end); end; end' "${1:-200000}" "$d"
"$bin" < "$d/in" > "$d/rattle" || exit 1
cmp "$d/julia" "$d/rattle" && echo "$(wc -l < "$d/in") pairs, $(grep -c Overflow "$d/julia") of them an OverflowError: no difference"
