#!/bin/bash
# A prover's own copy of this project: ./new.sh FOLDER
here=$(cd "$(dirname "$0")" && pwd); mkdir -p "$1/src" "$1/.cache"; cp "$here"/run.sh "$1/"; cp "$here"/../BRIEF.md "$1/"
for f in "$here"/src/*.antt; do [ "$(basename "$f")" = Edges.antt ] || cp "$f" "$1/src/"; done
[ -d "$here/.cache" ] && find "$here/.cache" -maxdepth 1 -mindepth 1 ! -name edges ! -name '*.log' ! -name 'Image.*' ! -name Try.antt -exec cp -r {} "$1/.cache/" \;
exit 0
