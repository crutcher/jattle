#!/bin/bash
# A folder for a prover of the second ten: ./new3.sh FOLDER
here=$(cd "$(dirname "$0")" && pwd); mkdir -p "$1/src" "$1/.cache" "$1/export" "$1/paths"; cp "$here"/{run.sh,look.sh,short.py,paths.py,LEMMAS.txt} "$here"/../BRIEF{,2,3,-MEM}.md "$1/"; cp "$here"/../export/{trace,mtrace,KBoot}.jl "$1/export/"
for f in "$here"/src/*.antt; do [ "$(basename "$f")" = Edges.antt ] || cp "$f" "$1/src/"; done; cp "$here"/.cache/p/*.txt "$1/paths/"; rm -f "$1/paths/time.txt"
find "$here/.cache" -maxdepth 1 -mindepth 1 ! -name edges ! -name 'look*' ! -name 'real*' ! -name paths ! -name p ! -name '*.log' ! -name '*.txt' ! -name '*.py' -exec cp -r {} "$1/.cache/" \;
sed -i "s#../antt/src/#../src/#" "$1"/export/*trace.jl
