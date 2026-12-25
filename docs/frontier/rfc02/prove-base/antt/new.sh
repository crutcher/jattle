#!/bin/bash
# A prover's own copy of this project: ./new.sh FOLDER
here=$(cd "$(dirname "$0")" && pwd); mkdir -p "$1/src" "$1/.cache"; cp "$here"/run.sh "$1/"; cp "$here"/look.sh "$here"/../BRIEF.md "$here"/../BRIEF2.md "$1/"; mkdir -p "$1/export" "$1/antt"; cp "$here"/../export/{trace,KBoot}.jl "$1/export/"
for f in "$here"/src/*.antt; do [ "$(basename "$f")" = Edges.antt ] || cp "$f" "$1/src/"; done
[ -d "$here/.cache" ] && find "$here/.cache" -maxdepth 1 -mindepth 1 ! -name edges ! -name look ! -name '*.log' ! -name 'Image.*' ! -name Try.antt -exec cp -r {} "$1/.cache/" \;
sed -i "s#../antt/src/Image.antt#../src/Image.antt#" "$1/export/trace.jl"; rmdir "$1/antt"; exit 0
