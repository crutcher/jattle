#!/bin/bash
# Sessions whose every answer was read and found true, kept as text: cases/NAME.jl walked with the commands in
# NAME.in must give NAME.out. `cases.sh --write` writes the outputs, to be read again.
cd "$(dirname "$0")/cases" || exit 1
walk=../../../../../bazel-bin/crates/verne/walk/walk_unproved
bad=0
for f in *.jl; do
  n=${f%.jl}
  if [ "${1:-}" = --write ]; then
    timeout 20 "$walk" "$f" < "$n.in" > "$n.out" 2>&1
  elif ! diff <(timeout 20 "$walk" "$f" < "$n.in" 2>&1) "$n.out" > /dev/null; then
    echo "differs: $n"
    bad=1
  fi
done
echo "$(ls ./*.jl | wc -l) sessions"
exit $bad
