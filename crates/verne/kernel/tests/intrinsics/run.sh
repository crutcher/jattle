#!/usr/bin/env bash
# run.sh SEED [SCALE [JULIA]]: builds the fuzzer on the kernel's intrinsics, asks rc1 and compares; files go to $OUT.
# Needs `bazel build --remote_download_outputs=all --output_groups=code //crates/verne/base @rattle//library/std` once.
set -euo pipefail
here="$(cd "$(dirname "$0")" && pwd)"; kernel="$here/../.."; root="$(git -C "$here" rev-parse --show-toplevel)"
seed="${1:-1}"; scale="${2:-1.0}"; julia="${3:-$HOME/.local/opt/julia-1.14.0-rc1/bin/julia}"
out="${OUT:-${TMPDIR:-/tmp}/kernel-intrinsics}"; src="$out/src"
rm -rf "$src"; mkdir -p "$src"
cp "$kernel"/src/{kernel,mem,errors,image,show,intrinsics}.rt "$src/"
cp "$here/types_stub.rt" "$src/types.rt"; cp "$here/stubs.rt" "$src/stubs.rt"
{
    printf '//! Asks `pure_intrinsic` every case that `gen.jl` wrote and compares with rc1'\''s answers, bit for bit.\n'
    printf '#![dialect(Rust)]\n#![targets("x86_64-linux")]\n\n#[macro_use]\nmod kernel;\n'
    for m in mem errors image show types intrinsics stubs; do echo "mod $m;"; done
    echo 'use crate::stubs::{cfuncs, dispatch, step, subtype};'
    cat "$here/fuzz.rt"
} > "$src/main.rt"

# Rattle, with each crate's dependencies named
bin="$root/bazel-bin"; rattle="$(sed -n 's/.*rattle=//p' "$root/user.bazelrc" | head -1)"
std=core,os,access,heap,global,alloc,std; crates=(); below=""
for c in ${std//,/ }; do crates+=("$c=$bin/external/rattle+/library/$c/$c.rti$below"); below="$below,$c"; done
all="${below#,}"; c="$bin/crates"
crates+=("facts=$c/rattle/facts/facts.rti,$all" "nat=$c/math/nat/nat.rti,$all,facts" "show=$c/rattle/show/show.rti,$all"
         "base=$c/verne/base/base.rti,$all,facts,nat,show")
nice -n 19 "$rattle/build/rattle" build --unproved --threads 4 -O3 --crate-name kernel --output "$out/fuzz" \
    --library-crates "$std" "${crates[@]}" "kernel=$src/main.rt,base,$all"

nice -n 19 "$julia" -O1 --startup-file=no "$here/gen.jl" "$kernel/export/walk.jl" "$out/image" "$out/cases" "$seed" "$scale" 2>&1 | grep "groups,"
nice -n 19 "$out/fuzz" "$out/image" "$out/cases" > "$out/out-$seed.txt"
awk -F'\t' -f "$here/table.awk" "$out/out-$seed.txt" > "$out/table-$seed.tsv"
grep -m40 MISMATCH "$out/out-$seed.txt" || true
grep TOTAL "$out/out-$seed.txt"; echo "$out/table-$seed.tsv"
