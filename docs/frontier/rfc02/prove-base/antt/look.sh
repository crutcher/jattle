#!/bin/bash
# Runs a call at variables, up to the first step whose outcome waits for a test, and shows the statement and what it reads.
#   ./look.sh 'x y' '[ mod_fn, int 0 x, int 0 y ]'
#   ./look.sh 'x y' '[ mod_fn, int 0 x, int 0 y ]' '4 2 (int 0 z)' '10 7 (bool true)'   go on: after 4 steps %2 is replaced by int 0 z, and so on. Steps are counted from the last answer
#   ./look.sh 'x y r' '[ mod_fn, int 0 x, int 0 y ]' '3 = (int 0 r)'        the statement that waits after 3 steps gives int 0 r
#   OPEN='sle mul' opens these words on the way, besides same_word and band: a run that waits at a test between numbers wants that.  FROM='head x y' starts at a state that `src/$USE.antt` exports instead.
#   HEAP=n looks at a run over a heap: at 1 a Vector{Int64} with n elements, at 2 its memory with unknown contents (a read waits; answer it with `=`). Call: '[ reverse_fn, own 20 1 ]'
#   STATE=1 prints the whole state there; KEEP='5 6' and KEEPV='43' print only these slots and values of the top frame.  MAX=2000 steps at most.
here=$(cd "$(dirname "$0")" && pwd); vars=$1; call=$2; shift 2
s="${FROM:-${HEAP:+heap ($HEAP), }calling $call []}"; all=0; state=State; LOOK="Fast Look"; img=Image; [ -z "$HEAP" ] || { state="Heap × State"; LOOK="Heap HLook"; img=MemImage; }; for a in "$@"; do set -- $a; k=$1; n=$2; all=$((all+k)); [ "$n" = = ] && all=$((all+1)); shift 2; if [ "$n" = = ]; then s="gives_ ($*) (fast $k ($s))"; else s="set $n ($*) (fast $k ($s))"; fi; done
ty=$(for v in $vars z_; do printf 'ℕ → '; done); 
# a project of its own, in which the words that aren't opened are names without a meaning, so that they stay as they are
[ -f "$here/antt-project.json" ] || "$here/run.sh" --version > /dev/null 2>&1; d=$here/.cache/${LOOKDIR:-look}; mkdir -p "$d/src" "$d/.cache"; cd "$d"; OPEN="same_word band $OPEN"; cp "$here/run.sh" .; for f in Kernel $img $([ -n "$HEAP" ] || echo Run) $LOOK ${USE:-}; do g=$here/src/$f.antt; [ -f "$g" ] || g=$here/look/$f.antt; cmp -s "$g" "src/$f.antt" || cp "$g" src/; done
printf 'pub mod Words\npub mod Kernel\n%spub mod Looking\n%s' "$(for f in $img $([ -n "$HEAP" ] || echo Run) $LOOK; do echo "pub mod $f"; done)
" "${USE:+pub mod $USE
}" > src/Lib.antt
python3 - "$here/src/Words.antt" "$OPEN" "$here/antt-project.json" <<'P'
import re, sys, json
s = open(sys.argv[1]).read(); keep = set(sys.argv[2].split()) | {"below_zero", "digits", "nearest", "unit"} & set(sys.argv[2].split()); names = []
def f(m):
    if m[1] in keep: return m[0]
    names.append(m[1]); return f"axiom pub {m[1]} : {m[2]}\n"
s = re.sub(r"^unfoldable pub (\w+) : ([^\n]*)\n(?:(?!unfoldable pub |-- ).*\n)*", f, s, flags=re.M)
s = re.sub(r"^unfolding (.*)$", lambda m: ("unfolding " + " ".join(x for x in m[1].split() if x in keep)) if any(x in keep for x in m[1].split()) else "", s, flags=re.M)
open("src/Words.antt.new", "w").write(s); j = json.load(open(sys.argv[3])); j["axioms"] = ["base.Words." + n for n in names] + ["base.HLook.contents"]; json.dump(j, open("antt-project.json", "w"))
P
cmp -s src/Words.antt.new src/Words.antt || mv src/Words.antt.new src/Words.antt
short() { python3 -c '
import re, sys
s = sys.stdin.read(); s = re.sub(r"(std|base|Prim|native)(\.[A-Za-z_]+)*\.", "", s); s = re.sub(r"^λ[^.]*\. ", "", s)
s = re.sub(r"x\x27+|y\x27+", lambda m: m[0][0], s)
# a choice, and a comparison of numbers, as they are written
def close(s, i):
    d = 0
    for j in range(i, len(s)):
        if s[j] == "(": d += 1
        if s[j] == ")": d -= 1
        if d < 0: return j
    return len(s)
cs = [(r" as \(λ x\. [^()]*\) \[ false ↦ λ x y\. y \| true ↦ λ x y\. x \]", "cond")]
for name, t in (("eqb", "false true false"), ("ltb", "true false false"), ("leb", "true true false")):
    a, b, c = t.split(); cs.append((r" as \(λ x\. Bool\) \[ lt ↦ %s \| eq ↦ %s \| gt ↦ %s \]" % (a, b, c), name))
cs.append((r" as \(λ x\. Bool\) \[ false ↦ true \| true ↦ false \]", "not"))
for _ in range(400):
    hit = None
    for r, name in cs:
        m = re.search(r, s)
        if m: hit = (m, name); break
    if not hit: break
    m, name = hit; d = 0; k = m.start() - 1
    while k >= 0:                       # back to the `elim` that this belongs to
        if s[k] == ")": d += 1
        if s[k] == "(":
            if d == 0: break
            d -= 1
        k -= 1
    head = s[k + 1:m.start()]; head = head[5:] if head.startswith("elim ") else head
    if name in ("eqb", "ltb", "leb"): head = re.sub(r"^\(compare (.*)\)$", r"\1", head, flags=re.S)
    s = s[:k + 1] + name + " " + head + s[m.end():]
s = s.replace("18446744073709551616", "2^64").replace("9223372036854775808", "2^63")
s = re.sub(r"\(cond ((?:[^()]|\((?:[^()]|\((?:[^()]|\([^()]*\))*\))*\))*)\) ", r"cond \1 ", s)
print(s, end="")'; }
w=$(for o in $OPEN; do printf '%s, ' "$o"; done)
write() { cat > src/Looking.antt <<X
from Prim.Native.Nat use suc, zero, ℕ, ◌*◌, ◌+◌, ◌-◌, ◌/◌, ◌%◌, ◌^◌
from std.Bool use Bool, cond, false, true
from std.List use List, [], ◌∷◌
from std.Option use Option, none, some
$([ -n "$HEAP" ] && echo "from base.MemImage use reverse_fn, searchsortedfirst_fn" || echo "from base.Image use $(grep -oE '^abbrev pub [a-z0-9_]+_fn ' "$here/src/Image.antt" | cut -d' ' -f3 | paste -sd, | sed 's/,/, /g')")
from base.Kernel use State, Val, blank, bool, fn, run, int, item, own, tup, obj, more, empty, ty, nothing, flt
$([ -n "$HEAP" ] && echo "from base.Heap use Heap
from base.HLook use Place, calling, contents, fast, gives_, heap, place, set, tags, trim" || echo "from base.Look use Place, gives_, place, set, tags
from base.Fast use fast, trim
from base.Run use calling")
${w:+from base.Words use ${w%, }}
${USE:+use base.$USE as U}
the_tags : $ty List ℕ
${OPEN:+unfolding $OPEN}
the_tags $vars z_ = tags ${MAX:-1500} ($s)
the_state : $ty $state
${OPEN:+unfolding $OPEN}
the_state $vars z_ = ${KEEP+trim [ $(echo $KEEP | sed 's/ /, /g') ] [ $(echo ${KEEPV:-0} | sed 's/ /, /g') ] }(fast $1 ($s))
the_place : $ty Option Place
${OPEN:+unfolding $OPEN}
the_place $vars z_ = place (fast $1 ($s))
X
}
most=${MAX:-3000}; from=0; ones=0      # 200 steps at a time: a longer list would be cut when it is printed
while :; do
  [ $((from+200)) -gt "$most" ] && span=$((most-from)) || span=200
  write 0; sed -i "s/= tags [0-9]* (/= tags $span (fast $from (/; /= tags /s/\$/)/" src/Looking.antt
  out=$(timeout 100 ./run.sh nf src/Looking.antt the_tags 2>&1 | grep -v 'note:'); head=$(echo "$out" | tr '\n' ' ' | sed 's/^λ[^.]*\. *//')
  got=$(echo "$head" | grep -oE '^(1 ∷ |◌∷◌ 1 \(|◌∷◌ \{[^}]*\} 1 \()*' | grep -oE '1( ∷| \()' | wc -l); next=$(echo "$head" | sed -E 's/^(1 ∷ |◌∷◌ 1 \()*(◌∷◌ )?//' | cut -c1-2)
  ones=$((ones+got)); from=$((from+span)); { [ "$got" = "$span" ] && [ "$from" -lt "$most" ]; } || break
done
[ "$ones" = 0 ] && next=none
case "$next" in
  2*) echo "done after $ones steps"; at=$ones; STATE=1;; 3*) echo "raised after $ones steps"; at=$ones; STATE=1;; 4*) echo "STUCK after $ones steps: the step before was"; at=$((ones-1));;
  "[]") echo "still running after $ones steps (MAX)"; at=$((ones-1));;
  *) [ "$ones" = 0 ] && { echo "nothing runs from there: a step of the path is wrong, or an earlier one already waits. $(echo "$out" | grep '^antt' | head -c 300)"; exit 1; }; echo "waits: the step after $((ones-1)) steps has no outcome yet"; at=$((ones-1));; esac
[ $all = 0 ] || echo "(counted from the last answer; $((all+at)) from the start of the call)"
write "$at"
timeout 100 ./run.sh nf src/Looking.antt the_place 2>&1 | grep -v 'note:' | short | head -c 2500; echo
[ -n "$STATE" ] && timeout 100 ./run.sh nf src/Looking.antt the_state 2>&1 | grep -v 'note:' | short | head -c 6000; echo
