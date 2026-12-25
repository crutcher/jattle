#!/bin/bash
# eval's specs and lemmas (contracts), or its proofs too (theorem --trial): eval.sh contracts|theorem [OPTIONS]
. $(dirname $0)/deps.sh
step=$1; shift
I=(); C=(); A=(); Q=(); R=()
for d in limits facts ast show base dispatch ir lexer nat syntax types; do I+=(--interface $O/$d.rti); C+=(--contracts $O/$d.contracts); done
for d in unicode utf8 normalize limits facts ast show base dispatch ir lexer nat syntax types; do R+=(--records $O/$d.contracts.records); done
[ $step = contracts ] && k=--antt || k=--spec
for f in $(cd crates/verne/eval/specs && find . -name '*.antt' | sed 's,^\./,,' | sort); do A+=($k $f=crates/verne/eval/specs/$f); done
for f in $(cd crates/verne/eval/lemmas && find . -name '*.antt' | sed 's,^\./,,' | sort); do A+=($k Lemmas/$f=crates/verne/eval/lemmas/$f); done
if [ $step = theorem ]; then for f in $(cd crates/verne/eval/proofs && ls *.antt); do Q+=(--antt $f=crates/verne/eval/proofs/$f); done; Q+=(--trial); fi
s=$(date +%s.%N)
run $step --threads ${T:-8} "$@" --untracked --crate-name eval --output $O/eval.$step "${LOGIC[@]}" "${LIBI[@]}" "${I[@]}" "${LIBC[@]}" "${C[@]}" "${A[@]}" "${Q[@]}" crates/verne/eval/src/lib.rt
echo "eval $step: $(echo "$(date +%s.%N) - $s" | bc) s"
