#!/bin/bash
# Runs Julia source files through the reference Julia and through verne, and compares what each writes
# (#794, item 3): the ad-hoc check of a feature before its conformance program is written.
#
#   tools/shell/compare_julia.sh FILE...        same, or a diff, for each file; exits 1 if any differ
#
# Stdout is compared as it is. Stderr is compared as the conformance reports compare it
# (tests/conformance/regenerate.sh): the file's path written FILE (Julia also writes `~` for the home
# directory), and Julia's stack trace cut, from `Stacktrace:` to the line before `in expression starting
# at`, since verne writes none. verne is the built binary: build `//crates/verne/cli/verne` first
# (`bazel build`), or the script says so. Julia is the reference, through `tools/shell/julia_probe.sh`.
set -euo pipefail
root=$(cd "$(dirname "$0")/../.." && pwd)
verne="$root/bazel-bin/$(bun "$root/tools/typescript/src/crate_dirs.ts" cli)/verne/verne"
[ -x "$verne" ] || { echo "error: no $verne: bazel build //$(bun "$root/tools/typescript/src/crate_dirs.ts" cli)/verne" >&2; exit 2; }
[ $# -gt 0 ] || { echo "usage: tools/shell/compare_julia.sh FILE..." >&2; exit 2; }
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
differ=0
for file in "$@"; do
  path=$(cd "$(dirname "$file")" && pwd)/$(basename "$file")
  home_path=${path/#$HOME/\~}
  normal() {
    sed -e "s#$path#FILE#g" -e "s#$home_path#FILE#g" \
      | sed -e '/^Stacktrace:$/,/^in expression starting at /{/^in expression starting at /!d}'
  }
  "$root/tools/shell/julia_probe.sh" "$path" > "$tmp/julia.out" 2> "$tmp/julia.err" || true
  "$verne" "$path" > "$tmp/verne.out" 2> "$tmp/verne.err" || true
  normal < "$tmp/julia.err" > "$tmp/julia.errn"
  normal < "$tmp/verne.err" > "$tmp/verne.errn"
  if cmp -s "$tmp/julia.out" "$tmp/verne.out" && cmp -s "$tmp/julia.errn" "$tmp/verne.errn"; then
    echo "same: $file"
  else
    differ=1
    echo "differ: $file"
    diff -u --label "julia stdout" --label "verne stdout" "$tmp/julia.out" "$tmp/verne.out" || true
    diff -u --label "julia stderr" --label "verne stderr" "$tmp/julia.errn" "$tmp/verne.errn" || true
  fi
done
exit "$differ"
