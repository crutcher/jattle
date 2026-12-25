#!/bin/bash
# Rewrites the expected output of the conformance tests from the reference Julia.
# Run it from any folder, with `julia` on the path. The tests themselves need no Julia.

set -euo pipefail
cd "$(dirname "$0")"

reference=$(cat ../../tools/reference_julia)
found=$(julia --startup-file=no -e 'print(VERSION)')
[ "$found" = "$reference" ] || { echo "error: the reference is Julia $reference, and this is $found" >&2; exit 1; }

for source in lex/*.jl; do
  julia --startup-file=no tools/tokens.jl "$source" > "${source%.jl}.tokens"
done

# The expected tokens in fixed/ are written by hand: Julia gets them wrong (ADR 0001). Once Julia gives
# them too, the bug is fixed upstream, and its case can be closed.
for source in fixed/*.jl; do
  if julia --startup-file=no tools/tokens.jl "$source" | cmp -s - "${source%.jl}.tokens"; then
    echo "note: Julia $reference now agrees on $source: close its ADR 0001 case" >&2
  fi
done

find parse -name '*.jl' | LC_ALL=C sort | while read -r source; do
  julia --startup-file=no tools/tree.jl "$source" > "${source%.jl}.tree"
  julia --startup-file=no tools/green.jl "$source" > "${source%.jl}.green"
done

# Each program's run: its status (`ok`, or Julia's whole `ERROR:` line after `ERROR: LoadError: `, #367)
# on the first line, then its warnings, then what it printed, as `julia FILE` gives them.
for source in run/*.jl; do
  out=$(mktemp)
  err=$(mktemp)
  if julia --startup-file=no "$source" > "$out" 2> "$err"; then
    status=ok
  else
    status=$(sed -n 's/^ERROR: \(LoadError: \)\{0,1\}//p' "$err" | head -1)
  fi
  # Lowering's warnings, as Julia's console logger renders them (#367), the file's path as FILE (verne
  # and Julia name it by its absolute path, #487): between the status and the output.
  warnings=$(sed -n -e '/^┌ Warning: /p' -e 's/^└ @ .*:\([0-9]*\)$/└ @ FILE:\1/p' "$err")
  { echo "$status"; [ -z "$warnings" ] || echo "$warnings"; cat "$out"; } > "${source%.jl}.out"
  # A program that warns writes to both streams: also what a pipe that takes both gets, in order (#957),
  # up to the error that ends it, if one does. (Into a file Julia buffers stdout, so the order differs.)
  if [ -n "$warnings" ]; then
    { julia --startup-file=no "$source" 2>&1 || true; } | cat | sed -e '/^ERROR: /,$d' -e 's/^└ @ .*:\([0-9]*\)$/└ @ FILE:\1/' \
      > "${source%.jl}.merged"
  fi
  rm -f "$out" "$err"
done

# Programs that end in a syntax error (#533): all that `julia FILE` writes to stderr, its absolute path
# written FILE (`tools/python/binary_check.py` puts the absolute path back, #487).
for source in syntax_errors/*.jl; do
  # Julia writes the path in full, and in a stack frame with `~` for the home directory.
  julia --startup-file=no "$source" 2>&1 > /dev/null | sed -e "s#$PWD/$source#FILE#g" -e "s#${PWD/#$HOME/\~}/$source#FILE#g" \
    > "${source%.jl}.err" || true
done

# Programs that end in an error at run time (#642): all that `julia FILE` writes to stderr, its paths
# written FILE, and its stack trace cut (from `Stacktrace:` to the line before `in expression starting
# at`), which Verne doesn't write.
for source in reports/*.jl; do
  julia --startup-file=no "$source" 2>&1 > /dev/null | sed -e "s#$PWD/$source#FILE#g" -e "s#${PWD/#$HOME/\~}/$source#FILE#g" \
    | sed -e '/^Stacktrace:$/,/^in expression starting at /{/^in expression starting at /!d}' > "${source%.jl}.err" || true
done

# Programs Verne must refuse (unsupported/README.md): each must be valid Julia, run without error.
for source in unsupported/*.jl; do
  julia --startup-file=no "$source" > /dev/null 2>&1 || { echo "error: Julia doesn't run $source" >&2; exit 1; }
done

# `<:` with type variables (subtype/README.md): Julia's answers to the cases, checked and recorded.
timeout 300 julia --startup-file=no subtype/cases.jl > subtype/record.txt 2> /dev/null ||
  { julia --startup-file=no subtype/cases.jl 2>&1 > /dev/null | grep -v '^Warning: detected a stack overflow' >&2; exit 1; }
