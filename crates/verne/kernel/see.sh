#!/usr/bin/env bash
# see.sh JULIA [FILE.jl]...: builds the kernel and its image once, runs each program on rc1 and on the kernel, and says whether they print
# the same. Without a file, it takes five of the conformance programs. JULIA is Julia 1.14.0-rc1.
set -euo pipefail
here="$(cd "$(dirname "$0")" && pwd)"; root="$(git -C "$here" rev-parse --show-toplevel)"
julia="$1"; shift
out="${SEE_OUT:-${TMPDIR:-/tmp}/verne-kernel-$(id -u)}"; mkdir -p "$out"
[ $# -gt 0 ] || set -- "$root"/tests/conformance/run/{closures,mutable_cycle_print,string_index,ranges,type_signatures}.jl
"$here/build.sh" "$here/src" "$out/kernel" -O3 2>/dev/null
[ -s "$out/base.img" ] || "$here/export/export.sh" "$julia" "$out/base.img" > "$out/export.txt" 2>&1
for f in "$@"; do
    want="$("$julia" -O1 --startup-file=no "$f" 2>/dev/null </dev/null || true)"
    got="$("$out/kernel" "$out/base.img" run "$f" 2>"$out/why" </dev/null || true)"
    printf '%s\n' "$got" | head -40
    if [ "$want" = "$got" ]; then echo "=== rc1 prints the same: ${f##*/}"; else echo "=== rc1 prints something else: ${f##*/}"; grep -am1 '^kernel: ' "$out/why" || true; fi
done
