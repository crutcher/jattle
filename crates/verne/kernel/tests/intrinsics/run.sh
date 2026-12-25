#!/usr/bin/env bash
# run.sh SEED [SCALE [MODE [JULIA]]]: builds the fuzzer on the kernel's intrinsics, asks rc1 and compares; files go to $OUT.
# MODE: `compiled` (rc1's compiled code against `pure_intrinsic`), `c` (its C functions against `intrinsic_runtime`) or
# `cross` (its C functions against `pure_intrinsic`, to see where the two differ).
# Needs `bazel build --remote_download_outputs=all --output_groups=code //crates/verne/base @rattle//library/std` once.
set -euo pipefail
here="$(cd "$(dirname "$0")" && pwd)"; kernel="$here/../.."; root="$(git -C "$here" rev-parse --show-toplevel)"
seed="${1:-1}"; scale="${2:-0.25}"; mode="${3:-compiled}"; julia="${4:-$HOME/.local/opt/julia-1.14.0-rc1/bin/julia}"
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

# Four processes share the groups, so that a run takes about a minute
runtime=0; [[ $mode == compiled ]] || runtime=1
ask=(); [[ $mode != c ]] || ask=(runtime)
pids=()
for i in 0 1 2 3; do
    (
        base="$out/$mode-$seed-$i"
        PART=$i/4 RUNTIME=$runtime nice -n 19 "$julia" -O1 --startup-file=no "$here/gen.jl" "$kernel/export/walk.jl" "$base.image" "$base.cases" \
            "$seed" "$scale" > "$base.log" 2>&1 || { tail -20 "$base.log"; exit 1; }
        nice -n 19 "$out/fuzz" "$base.image" "$base.cases" "${ask[@]}" > "$base.txt"
        rm "$base.image" "$base.cases"
    ) &
    pids+=($!)
done
for p in "${pids[@]}"; do wait "$p"; done
all="$out/out-$mode-$seed.txt"; cat "$out/$mode-$seed-"[0-3].txt > "$all"
awk -F'\t' -f "$here/table.awk" "$all" > "$out/table-$mode-$seed.tsv"
grep -m40 MISMATCH "$all" || true
awk '/^TOTAL/ { c += $2; g += $5; for (i = 2; i <= NF; i++) { if ($i ~ /^mismatches/) w += $(i-1); if ($i == "gave") u += $(i-1) } }
     END { print c " cases, " g " groups, " w+0 " mismatches, " u+0 " gave up" }' "$all"
echo "$out/table-$mode-$seed.tsv"
