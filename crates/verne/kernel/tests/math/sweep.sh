#!/usr/bin/env bash
# With UNDECIDED=1 the kernel answers questions that it would otherwise stop at, as compiled code does, and the places are listed.
# sweep.sh KERNEL IMAGE JULIA OUT [COUNT]: Base's elementary functions on COUNT arguments each, in 8 parts at once, and what differs.
set -euo pipefail
kernel="$1" image="$2" julia="$3" out="$4" count="${5:-200}"
here="$(cd "$(dirname "$0")" && pwd)"
mkdir -p "$out"
for p in 1 2 3 4 5 6 7 8; do
  (SWEEP="$p/8/$count" nice -n 19 "$julia" -O1 --startup-file=no "$here/sweep.jl" > "$out/$p.julia" 2> "$out/$p.julia.err" < /dev/null || true
   SWEEP="$p/8/$count" nice -n 19 "$kernel" "$image" run "$here/sweep.jl" ${UNDECIDED:+--undecided-as-compiled} > "$out/$p.kernel" 2> "$out/$p.kernel.err" < /dev/null || true) &
done
wait
cat "$out"/*.julia | wc -l
for p in 1 2 3 4 5 6 7 8; do
  paste -d '|' "$out/$p.julia" "$out/$p.kernel" | awk -F '|' '$2 != "" { split($1, a, " "); k = a[1] " " a[2] " " a[3]; n[k]++; if ($1 != $2) { d[k]++; if (!(k in e)) e[k] = $1 " / " $2 } }
    END { for (k in n) { all += n[k]; if (k in d) print k ": " d[k] " of " n[k] " differ, as in " e[k] } print "part: " all " compared" }'
  grep -m1 -A3 '^kernel' "$out/$p.kernel.err" || true
done
grep -h '^undecided' "$out"/*.kernel.err | sed 's/ at [^ ]*, statement [0-9]*//g; s/undecided [0-9]* times: *//' | sort | uniq -c | sort -rn | head -${TOP:-20} || true
