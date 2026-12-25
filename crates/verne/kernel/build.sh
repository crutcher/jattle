#!/usr/bin/env bash
# build.sh SRC OUT [OPTION]...: compiles the kernel straight with Rattle, without Bazel and without proofs, for a quick loop.
# It needs `bazel build --output_groups=code //crates/verne/base @rattle//library/std` once. -O3 as an option for timing.
set -euo pipefail
root="$(git -C "$(dirname "$0")" rev-parse --show-toplevel)"; bin="$root/bazel-bin"
rattle="$(sed -n 's/.*rattle=//p' "$root/user.bazelrc" | head -1)"
src="$1"; out="$2"; shift 2
crates=(); std=core,os,access,heap,global,alloc,std
for c in ${std//,/ }; do crates+=("$c=$bin/external/rattle+/library/$c/$c.rti"); done
for c in $(cd "$bin" && ls crates/rattle/*/*.rti crates/math/*/*.rti crates/verne/base/base.rti 2>/dev/null | grep -v tests); do
    name="$(basename "$c" .rti)"; [[ "$name" == "$(basename "$(dirname "$c")")" ]] && deps+=("$name=$bin/$c")
done
exec nice -n 19 "$rattle/build/rattle" build --unproved --threads 4 "$@" --crate-name kernel --output "$out" \
    --library-crates "$std" "${crates[@]}" ${EXTRA_CRATES:-} "kernel=$src/main.rt,base,std"
