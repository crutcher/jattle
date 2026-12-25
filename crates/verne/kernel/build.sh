#!/usr/bin/env bash
# build.sh SRC OUT [OPTION]...: compiles the kernel straight with Rattle, without Bazel and without proofs, for a quick loop.
# It needs `bazel build --output_groups=code //crates/verne/base @rattle//library/std` once. -O3 as an option for speed.
set -euo pipefail
root="$(git -C "$(dirname "$0")" rev-parse --show-toplevel)"; bin="$root/bazel-bin"
rattle="$(sed -n 's/.*rattle=//p' "$root/user.bazelrc" | head -1)"
src="$1"; out="$2"; shift 2
std=core,os,access,heap,global,alloc,std; crates=(); before=""
for c in ${std//,/ }; do crates+=("$c=$bin/external/rattle+/library/$c/$c.rti$before"); before="$before,$c"; done
all="${before#,}"
crates+=("facts=$bin/crates/rattle/facts/facts.rti,$all" "nat=$bin/crates/math/nat/nat.rti,$all,facts"
    "utf8=$bin/crates/util/utf8/utf8.rti,$all" "normalize=$bin/crates/util/normalize/normalize.rti,$all,utf8"
    "show=$bin/crates/rattle/show/show.rti,$all" "base=$bin/crates/verne/base/base.rti,$all,facts,nat,show")
exec nice -n 19 "$rattle/build/rattle" build --unproved --threads 4 "$@" --crate-name kernel --output "$out" \
    --library-crates "$std" "${crates[@]}" "kernel=$src/main.rt,base,normalize,utf8,$all"
