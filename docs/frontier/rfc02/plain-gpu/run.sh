#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
case "${1:-full}" in
    full) capacity=100000000 ;;
    tails) capacity=1048576 ;;
    small|edges|memcheck) capacity=10000 ;;
    *) echo 'usage: run.sh [full|small|edges|tails|memcheck]' >&2; exit 2 ;;
esac
work=$(mktemp -d "${EVAL_WORK:?set EVAL_WORK to a scratch directory}/map.XXXXXXXX")
trap 'rm -f "$work/arrays" "$work/map.so"; rmdir "$work"' EXIT
export TMPDIR="$work"
julia=${JULIA:-$HOME/.local/opt/julia-1.14.0-rc1/bin/julia}
nvcc=$(readlink -f "$(command -v nvcc)")
bun generate.ts --check
mode=${1:-full}
if [[ $mode == full ]]; then ./check.sh; fi
"$nvcc" --version | grep 'compilation tools'
"$nvcc" -std=c++17 -O3 -arch=sm_89 --shared -Xcompiler=-fPIC driver.cu -o "$work/map.so"
runner=()
if [[ $mode == memcheck ]]; then
    runner=("$(dirname "$nvcc")/compute-sanitizer" --tool memcheck --error-exitcode 42)
    mode=edges
fi
"${runner[@]}" "$julia" -O1 --startup-file=no --threads=1 bench.jl "$work/map.so" "$work/arrays" "$capacity" "$mode"
