#!/usr/bin/env bash
# See the claim in half a minute: five small files on the real `verne`, each on both evaluators. What they print and how they end is the same, but for
# one thing that the theorem allows: the recursion gives a statement's output only when the statement ends.
set -u
cd "$(git rev-parse --show-toplevel)" || exit 1
verne=$PWD/bazel-bin/crates/verne/cli/verne/verne
[ -x "$verne" ] || nice -n 19 bazel build //crates/verne/cli/verne || exit 1
dir=$(mktemp -d) && trap 'rm -rf "$dir"' EXIT && cd "$dir" || exit 1

show() { # NAME, what to expect, the program
  printf '%s\n' "$3" > "$1.jl"
  printf '\n== %s\n' "$2"
  for evaluator in --machine --recursion; do
    timeout 1 "$verne" $evaluator "$1.jl" > out 2> err; status=$?
    [ $status = 124 ] && status='still running after one second'
    printf '%-12s stdout: %-28s exit: %s\n' "$evaluator" "$(head -5 out | tr '\n' ' ')$([ "$(wc -l < out)" -gt 5 ] && echo ...)" "$status"
    head -1 err | cut -c1-110 | sed 's/^/             stderr: /'
  done
}
show ends 'It ends.' 'f(n) = n < 2 ? n : f(n - 1) + f(n - 2)
println(f(15))'
show fails 'It fails, after it has printed.' 'println(1)
println(undefined_name)
println(2)'
show syntax 'A syntax error in line 3: the lines before it still run.' 'println(1)
println(2)
x = [1'
show limit 'Too many calls: a limit of ours, told in the words of an exception (RFC 01 is about this).' 'f(n) = f(n + 1) + 1
println(1)
f(0)'
show counts 'It never ends, and prints every number.' 'i = 1
while true
  println(i)
  global i += 1
end'
