#!/usr/bin/env bash
# build.sh SRC OUT [OPTION]...: compiles the kernel straight with Rattle, without Bazel and without proofs, for a quick loop.
# It needs the code of the crates it uses once, which bazel fetches only for targets that are named:
#   bazel build --output_groups=code @rattle//library/{core,os,access,heap,global,alloc,std} //crates/{rattle/{facts,show},math/nat} \
#     //crates/util/{utf8,normalize,unicode} //crates/verne/{base,semantics,lexer,ir,xir,syntax,types,ast,dispatch,eval,lower,cli}
# -O3 as an option for speed.
set -euo pipefail
root="$(git -C "$(dirname "$0")" rev-parse --show-toplevel)"; bin="$root/bazel-bin"
rattle="$(sed -n 's/.*rattle=//p' "$root/user.bazelrc" | head -1)"
src="$1"; out="$2"; shift 2
std=core,os,access,heap,global,alloc,std; crates=(); before=""
for c in ${std//,/ }; do crates+=("$c=$bin/external/rattle+/library/$c/$c.rti$before"); before="$before,$c"; done
all="${before#,}"
# in an order where each crate comes after those it uses; the last thirteen are Verne's front end (src/front.rt)
for c in rattle/facts math/nat util/utf8 util/normalize rattle/show verne/base util/unicode verne/semantics verne/lexer verne/ir verne/xir \
    verne/syntax verne/types verne/ast verne/dispatch verne/eval verne/lower verne/cli; do
    n="${c##*/}"; crates+=("$n=$bin/crates/$c/$n.rti,$all"); all="$all,$n"
done
exec nice -n 19 "$rattle/build/rattle" build --unproved --threads 4 "$@" --crate-name kernel --output "$out" \
    --library-crates "$std" "${crates[@]}" "kernel=$src/main.rt,$all"
