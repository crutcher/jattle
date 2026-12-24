#!/bin/bash
# Shows what the reference Julia lowers a program to, by the path the project follows (#794, item 7): the
# scope oracle's own `scopes` (tools/julia/difftest/lower.jl), which difftest compares verne with. Julia
# 1.14 has two lowerers, JuliaLowering and the older flisp, whose messages and order of errors differ
# (docs/PITFALLS.md), so a probe written by hand can answer for the wrong one.
#
#   tools/shell/lower_probe.sh FILE...                  each file: one top-level expression
#   tools/shell/lower_probe.sh -e CODE                  the same, from the command line
#   tools/shell/lower_probe.sh --known x,y FILE...      with the globals x and y already defined
#
# For each program it prints what `scopes` answers, `L:` its locals, `W:` the names it warns about and
# `E:` its lowering error (`-` for none, `other` for one that the oracle has no name for), or `error` if
# it isn't one whole expression. Under that come Julia's own words: the error, or the warnings and the
# lowered code. `--known` takes the names the oracle can define, x, y, z and i, and holds for the programs
# after it: a soft scope's warning depends on which globals exist. The program also runs, in a module of
# its own, so one that never ends hangs the probe; what it prints is dropped. Julia is the reference,
# through `tools/shell/julia_probe.sh`.
set -euo pipefail
root=$(cd "$(dirname "$0")/../.." && pwd)
usage() { echo "usage: tools/shell/lower_probe.sh [--known x,y,z,i] FILE... | -e CODE" >&2; exit 2; }
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
known=0
names=()
# A program from stdin, as the oracle reads one: its bytes in hex, or 0 for none.
add() {
  local hex
  hex=$(od -An -v -tx1 | tr -d ' \n')
  names+=("$1")
  echo "probe $known ${hex:-0}" >> "$tmp/cases"
}
while [ $# -gt 0 ]; do
  case $1 in
    --known)
      [ $# -gt 1 ] || usage
      mask=0
      for name in ${2//,/ }; do
        # The bits of `NAMES` in lower.jl.
        case $name in
          x) mask=$((mask | 1)) ;;
          y) mask=$((mask | 2)) ;;
          z) mask=$((mask | 4)) ;;
          i) mask=$((mask | 8)) ;;
          *) echo "error: --known takes x, y, z and i, the names the oracle can define, not $name" >&2; exit 2 ;;
        esac
      done
      known=$(printf %x "$mask")
      shift 2 ;;
    -e)
      [ $# -gt 1 ] || usage
      add "-e" < <(printf %s "$2")
      shift 2 ;;
    -*) usage ;;
    *)
      [ -r "$1" ] || { echo "error: can't read $1" >&2; exit 2; }
      add "$1" < "$1"
      shift ;;
  esac
done
[ -s "$tmp/cases" ] || usage
# This variable makes Julia lower with flisp.
unset JULIA_USE_FLISP_LOWERING
"$root/tools/shell/julia_probe.sh" "$root/tools/julia/difftest/oracle.jl" lower_probe.jl < "$tmp/cases" > "$tmp/answers"
for name in "${names[@]}"; do
  read -r answer <&3
  printf '%s: %b\n' "$name" "$(sed 's/../\\x&/g' <<< "$answer")"
done 3< "$tmp/answers"
