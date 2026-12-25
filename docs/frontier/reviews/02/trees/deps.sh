#!/bin/bash
# interfaces and contracts of eval's dependencies, one after the other, without Bazel
S=$STATE
. $S/foundations/rattle/common.sh
W=$ROOT O=$S/s10/state; cd $W
run() { nice -n 19 taskset -c 16-23 $RT "$@" 2>&1 | sed 's/\x1b\[[0-9;]*m//g' | head -${LINES_MAX:-30}; }
LIBI=(--interface $P/library/core/core.rti --interface $P/library/std/std.rti)
LIBC=(); for l in core os access global alloc heap std; do LIBC+=(--contracts $P/library/$l/$l.contracts); done
dep() { # path deps...
  local path=$1 n=${1##*/}; shift
  local I=() C=() A=()
  for d in "$@"; do I+=(--interface $O/$d.rti); C+=(--contracts $O/$d.contracts); done
  for d in specs lemmas; do for f in $(cd crates/$path/$d 2>/dev/null && find . -name '*.antt' | sed 's,^\./,,' | sort); do
    [ $d = lemmas ] && A+=(--antt Lemmas/$f=crates/$path/$d/$f) || A+=(--antt $f=crates/$path/$d/$f); done; done
  [ -f crates/$path/proofs/Impls.antt ] && A+=(--antt ../proofs/Impls.antt=crates/$path/proofs/Impls.antt)
  local t=$SECONDS
  run interface --crate-name $n --output $O/$n.rti "${LIBI[@]}" "${I[@]}" crates/$path/src/lib.rt
  [ -s $O/$n.contracts ] || run contracts --threads 8 --untracked --crate-name $n --output $O/$n.contracts "${LOGIC[@]}" "${LIBI[@]}" "${I[@]}" "${LIBC[@]}" "${C[@]}" "${A[@]}" crates/$path/src/lib.rt
  echo "$n $((SECONDS-t))s $(ls $O | grep -c "^$n\.")"
}
