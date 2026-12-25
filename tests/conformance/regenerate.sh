#!/bin/bash
# Rewrites the expected output of the conformance tests from the reference Julia.
# Run it from any folder, with the reference Julia installed (`julia`, or juliaup's `julia +VERSION`). The
# tests themselves need no Julia.

set -euo pipefail
cd "$(dirname "$0")"

# The reference Julia with the reference profile's command line, `julia -O1 --startup-file=no` (ADR 0008,
# `tools/reference_julia_flags`), as tools/shell/julia_probe.sh finds it and checks its version.
reference=$(cat ../../tools/reference_julia)
mapfile -t julia < <(../../tools/shell/julia_probe.sh --command)
[ ${#julia[@]} -gt 0 ] || exit 1

# The reduction proviso (docs/design/fidelity.md): under `-O1`, float reductions add in source order only
# while the system image compiles none of them. Every expectation below rests on it.
proviso=$("${julia[@]}" ../../tools/julia/reduction_proviso.jl) || { echo "$proviso" >&2; echo "error: the reduction proviso fails" >&2; exit 1; }

for source in lex/*.jl; do
  "${julia[@]}" tools/tokens.jl "$source" > "${source%.jl}.tokens"
done

# The expected tokens in fixed/ are written by hand: Julia gets them wrong (ADR 0001). Once Julia gives
# them too, the bug is fixed upstream, and its case can be closed.
for source in fixed/*.jl; do
  if "${julia[@]}" tools/tokens.jl "$source" | cmp -s - "${source%.jl}.tokens"; then
    echo "note: Julia $reference now agrees on $source: close its ADR 0001 case" >&2
  fi
done

# A parse test is a source and its `.tree` (#755, parser/check/README.md). The lossless `.green` is
# optional: rewritten where a test has one, and never added, so a test written as a pair stays one.
find parse -name '*.jl' | LC_ALL=C sort | while read -r source; do
  "${julia[@]}" tools/tree.jl "$source" > "${source%.jl}.tree"
  if [ -f "${source%.jl}.green" ]; then
    "${julia[@]}" tools/green.jl "$source" > "${source%.jl}.green"
  fi
done

# How each program is compared (#1535; docs/design/fidelity.md, "Comparing output"): its `# compare:`
# header, or its folder's default in compare_defaults.txt, names its modes, and
# tools/typescript/src/compare.ts applies them; binary_check.py applies them to verne's side. `normal
# FILE [--merged]` is a run of FILE's output, normalised by FILE's modes.
compare=(bun ../../tools/typescript/src/compare.ts)
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
"${compare[@]}" modes run/*.jl syntax_errors/*.jl reports/*.jl > "$work/modes"
normal() { "${compare[@]}" normalize "$@"; }
has_mode() { awk -F '\t' -v f="$1" -v m="$2" '$1 == f && (" " $2 " ") ~ (" " m " ") { y = 1 } END { exit !y }' "$work/modes"; }
merged() { has_mode "$1" merged; }

# `record SOURCE TARGET`: stdin, a new expectation for SOURCE, written to TARGET. A `float` program's
# (#1634) is kept as it was where the new one agrees with it by the float relation, so that a profile's
# last-place wobble in a float doesn't rewrite it; any other change, and every `exact` program's,
# rewrites it.
record() {
  local source=$1 target=$2
  cat > "$work/new"
  if [ -f "$target" ] && has_mode "$source" float && "${compare[@]}" agree "$source" "$target" "$work/new" 2> /dev/null; then
    return
  fi
  mv "$work/new" "$target"
}

# A `merged` program (#957): what one pipe that takes both streams gets, in order, up to the error that
# ends the run, if one does, where that holds more than stdout alone. (Into a file Julia buffers stdout,
# so the order differs there.) A stale `.merged` file is removed.
record_merged() {
  local source=$1 stdout=$2
  { "${julia[@]}" "$source" 2>&1 || true; } | normal --merged "$source" > "$work/merged"
  if normal "$source" < "$stdout" | cmp -s - "$work/merged"; then
    rm -f "${source%.jl}.merged"
  else
    record "$source" "${source%.jl}.merged" < "$work/merged"
  fi
}

# Each program's run: its status (`ok`, or Julia's whole `ERROR:` line after `ERROR: LoadError: `, #367)
# on the first line, then lowering's warnings as Julia's console logger renders them (#367), then what
# it printed, as `julia FILE` gives them. (`run/`'s default modes write the file's path FILE: Verne and
# Julia name it by its absolute path, #487.)
for source in run/*.jl; do
  out=$work/out
  err=$work/err
  if "${julia[@]}" "$source" > "$out" 2> "$err"; then
    status=ok
  else
    status=$(sed -n 's/^ERROR: \(LoadError: \)\{0,1\}//p' "$err" | head -1)
  fi
  warnings=$(sed -n -e '/^┌ Warning: /p' -e '/^└ @ /p' "$err")
  { echo "$status"; [ -z "$warnings" ] || echo "$warnings"; cat "$out"; } | normal "$source" | record "$source" "${source%.jl}.out"
  if merged "$source"; then record_merged "$source" "$out"; fi
done

# Programs that end in a syntax error (#533), and programs that end in an error at run time (#642): all
# that `julia FILE` writes to stderr, by their modes (by default, the path written FILE, which
# binary_check.py puts back, #487; and for `reports/`, the stack trace cut, which Verne doesn't write).
for source in syntax_errors/*.jl reports/*.jl; do
  { "${julia[@]}" "$source" 2>&1 > /dev/null || true; } | normal "$source" | record "$source" "${source%.jl}.err"
  if merged "$source"; then
    { "${julia[@]}" "$source" 2> /dev/null || true; } > "$work/out"
    record_merged "$source" "$work/out"
  fi
done

# Programs Verne must refuse (unsupported/README.md): each must be valid Julia, run without error.
for source in unsupported/*.jl; do
  "${julia[@]}" "$source" > /dev/null 2>&1 || { echo "error: Julia doesn't run $source" >&2; exit 1; }
done

# `<:` with type variables (subtype/README.md): Julia's answers to the cases, checked and recorded.
timeout 300 "${julia[@]}" subtype/cases.jl > subtype/record.txt 2> /dev/null ||
  { "${julia[@]}" subtype/cases.jl 2>&1 > /dev/null | grep -v '^Warning: detected a stack overflow' >&2; exit 1; }
