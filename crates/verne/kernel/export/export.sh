#!/usr/bin/env bash
# export.sh JULIA OUT: writes the image of a freshly started Julia. Its standard output and error are files, as a program's are in the kernel's runs.
set -euo pipefail
here="$(cd "$(dirname "$0")" && pwd)"
"$1" -O1 --startup-file=no --history-file=no -e "let m = Module(:KernelExport); Base.include(m, \"$here/walk.jl\"); Core.eval(m, :(write_image(\"$2\"))); end" > "$2.stdout" 2> "$2.stderr" || { cat "$2.stderr" >&2; exit 1; }
cat "$2.stderr"
rm -f "$2.stdout" "$2.stderr"
