#!/bin/bash
# Checks the toy with AnTT alone. RATTLE is the Rattle checkout (docs/TOOLCHAIN.md puts it beside this
# repository); ANTT is its pinned antt binary. The project file mounts Rattle's library by absolute path,
# as tools/shell/spec_check.sh's does, so it is written here rather than kept.
set -eu
cd "$(dirname "$0")"
rattle=$(realpath "${RATTLE:-$(git rev-parse --show-toplevel)/../rattle}")
cat > antt-project.json <<JSON
{"name": "toy", "mounts": {"std": "$rattle/antt/lib", "native": "$rattle/antt/lib/native"}, "native-extensions": ["nat"]}
JSON
"${ANTT:-antt}" check --no-cache src
