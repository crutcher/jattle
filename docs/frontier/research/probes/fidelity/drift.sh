#!/bin/bash
# $1 label, rest julia command. Runs run/ and reports/ and syntax_errors/ programs, normalized as regenerate.sh.
C=$(git rev-parse --show-toplevel)/tests/conformance
label=$1; shift; mkdir -p out/$label
for d in run reports syntax_errors; do for src in $C/$d/*.jl; do
 n=$d.$(basename $src .jl); o=out/$label/$n
 timeout 60 "$@" --startup-file=no $src >$o.out 2>$o.err; st=$?
 if [ $d = run ]; then
   s=ok; [ $st = 0 ] || s=$(sed -n 's/^ERROR: \(LoadError: \)\{0,1\}//p' $o.err | head -1)
   w=$(sed -n -e '/^┌ Warning: /p' -e 's/^└ @ .*:\([0-9]*\)$/└ @ FILE:\1/p' $o.err)
   { echo "$s"; [ -z "$w" ] || echo "$w"; cat $o.out; } >$o.norm; cmp -s $o.norm $C/run/$(basename $src .jl).out || echo "$n"
 else
   sed -e "s#$src#FILE#g" -e "s#${src/#$HOME/\~}#FILE#g" $o.err | { if [ $d = reports ]; then sed -e '/^Stacktrace:$/,/^in expression starting at /{/^in expression starting at /!d}'; else cat; fi; } >$o.norm
   cmp -s $o.norm $C/$d/$(basename $src .jl).err || echo "$n"
 fi
done; done
