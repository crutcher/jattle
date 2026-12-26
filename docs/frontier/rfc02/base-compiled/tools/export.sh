#!/bin/bash
# Refresh the two exports in scratch space. The first one belongs to
# unknown-inputs. Refuse a mismatch instead of editing that dependency.
set -euo pipefail
cd "$(dirname "$0")/.."
: "${EVAL_WORK:?choose a scratch directory}"
julia=${JULIA:-"$HOME/.local/opt/julia-1.14.0-rc1/bin/julia"}
export_image() {
    nice -n 19 "$julia" -O1 --startup-file=no --threads=1 -C x86-64 \
        ../definition/tools/export.jl --batch "$1" "$EVAL_WORK"
    sed -E '/-- .*detours/ s@(~?/)[^ ]*/definition/tools/export\.jl@definition/tools/export.jl@' \
        "$EVAL_WORK/$2.antt" > "$EVAL_WORK/$2.clean"
}
export_image ../unknown-inputs/base/gcd.jl GcdImage
cmp "$EVAL_WORK/GcdImage.clean" ../unknown-inputs/src/BaseImage.antt
export_image tools/words.jl WordsImage
cp "$EVAL_WORK/WordsImage.clean" words/src/Image.antt
