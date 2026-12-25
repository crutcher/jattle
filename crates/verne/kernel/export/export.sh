#!/usr/bin/env bash
# export.sh JULIA OUT [PACKAGE...]: writes the image of a freshly started Julia. Its standard output and error are files, as a program's are in the kernel's runs.
# With packages, they are loaded first, and `Main` has them.
set -euo pipefail
julia="$1" out="$2"
shift 2
load=""
for p in "$@"; do load="$load using $p;"; done
here="$(cd "$(dirname "$0")" && pwd)"
"$julia" -O1 --startup-file=no --history-file=no -e "$load let m = Module(:KernelExport); Base.include(m, \"$here/walk.jl\"); Core.eval(m, :(write_image(\"$out\"))); end" > "$out.stdout" 2> "$out.stderr" || { cat "$out.stderr" >&2; exit 1; }
cat "$out.stderr"
rm -f "$out.stdout" "$out.stderr"
