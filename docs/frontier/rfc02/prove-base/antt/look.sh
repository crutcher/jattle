#!/bin/bash
# Runs a call at variables, up to the first step whose outcome waits for a test, and shows the statement and what it reads.
#   ./look.sh 'x y' '[ mod_fn, int 0 x, int 0 y ]'
#   ./look.sh 'x y' '[ mod_fn, int 0 x, int 0 y ]' '4 2 (int 0 z)' '10 7 (bool true)'   go on: after 4 steps %2 is replaced by int 0 z, and so on. Steps are counted from the last answer
#   ./look.sh 'x y r' '[ mod_fn, int 0 x, int 0 y ]' '3 = (int 0 r)'        the statement that waits after 3 steps gives int 0 r
#   OPEN='same_word mul' opens these words on the way.  FROM='head x y' starts at a state that `src/$USE.antt` exports instead.
#   STATE=1 prints the whole state there.  MAX=2000 steps at most.
here=$(cd "$(dirname "$0")" && pwd); vars=$1; call=$2; shift 2
s="${FROM:-calling $call []}"; for a in "$@"; do set -- $a; k=$1; n=$2; shift 2; if [ "$n" = = ]; then s="gives_ ($*) (fast $k ($s))"; else s="set $n ($*) (fast $k ($s))"; fi; done
ty=$(for v in $vars z; do printf 'ℕ → '; done); w=$(for o in $OPEN; do printf '%s, ' "$o"; done)
# a project of its own, in which the words that aren't opened are names without a meaning, so that they stay as they are
d=$here/.cache/look; mkdir -p "$d/src" "$d/.cache"; cd "$d"; cp "$here/run.sh" .; for f in Kernel Image Run Fast Look ${USE:-}; do cmp -s "$here/src/$f.antt" "src/$f.antt" || cp "$here/src/$f.antt" src/; done
printf 'pub mod Words\npub mod Kernel\npub mod Image\npub mod Run\npub mod Fast\npub mod Look\npub mod Looking\n%s' "${USE:+pub mod $USE
}" > src/Lib.antt
python3 - "$here/src/Words.antt" "$OPEN" "$here/antt-project.json" <<'P'
import re, sys, json
s = open(sys.argv[1]).read(); keep = set(sys.argv[2].split()) | {"below_zero", "digits", "nearest", "unit"} & set(sys.argv[2].split()); names = []
def f(m):
    if m[1] in keep: return m[0]
    names.append(m[1]); return f"axiom pub {m[1]} : {m[2]}\n"
s = re.sub(r"^unfoldable pub (\w+) : ([^\n]*)\n(?:(?!unfoldable pub |-- ).*\n)*", f, s, flags=re.M)
s = re.sub(r"^unfolding (.*)$", lambda m: ("unfolding " + " ".join(x for x in m[1].split() if x in keep)) if any(x in keep for x in m[1].split()) else "", s, flags=re.M)
open("src/Words.antt.new", "w").write(s); j = json.load(open(sys.argv[3])); j["axioms"] = ["base.Words." + n for n in names]; json.dump(j, open("antt-project.json", "w"))
P
cmp -s src/Words.antt.new src/Words.antt || mv src/Words.antt.new src/Words.antt
short() { sed -E 's/(std|base|Prim|native)(\.[A-Za-z_]+)*\.//g; s/^λ[^.]*\. //'; }
write() { cat > src/Looking.antt <<X
from Prim.Native.Nat use suc, zero, ℕ, ◌*◌, ◌+◌, ◌-◌, ◌/◌, ◌%◌, ◌^◌
from std.Bool use Bool, cond, false, true
from std.List use List, [], ◌∷◌
from std.Option use Option
from base.Image use binomial_fn, fld_fn, gcd_fn, invmod_fn, ispow2_fn, isqrt_fn, lcm_fn, mod_fn, ndigits_fn, power_by_squaring_fn
from base.Kernel use State, Val, bool, fn, int, tup, obj, more, empty, ty, nothing, flt
from base.Look use Place, gives_, place, set, tags
from base.Fast use fast
from base.Run use calling
${w:+from base.Words use ${w%, }}
${USE:+use base.$USE as U}
the_tags : $ty List ℕ
${OPEN:+unfolding $OPEN}
the_tags $vars z = tags ${MAX:-1500} ($s)
the_state : $ty State
${OPEN:+unfolding $OPEN}
the_state $vars z = fast $1 ($s)
the_place : $ty Option Place
${OPEN:+unfolding $OPEN}
the_place $vars z = place (fast $1 ($s))
X
}
write 0
out=$(timeout 100 ./run.sh nf src/Looking.antt the_tags 2>&1 | grep -v 'note:'); head=$(echo "$out" | tr '\n' ' ' | sed 's/^λ[^.]*\. *//')
ones=$(echo "$head" | grep -oE '^(1 ∷ |◌∷◌ 1 \(|◌∷◌ \{[^}]*\} 1 \()*' | grep -oE '1( ∷| \()' | wc -l); next=$(echo "$head" | sed -E 's/^(1 ∷ |◌∷◌ 1 \()*(◌∷◌ )?//' | cut -c1-2)
case "$next" in
  2*) echo "done after $ones steps"; at=$ones; STATE=1;; 3*) echo "raised after $ones steps"; at=$ones; STATE=1;; 4*) echo "STUCK after $ones steps: the step before was"; at=$((ones-1));;
  "[]") echo "still running after $ones steps (MAX)"; at=$((ones-1));;
  *) [ "$ones" = 0 ] && { echo "nothing runs from there: a step of the path is wrong, or an earlier one already waits. $(echo "$out" | grep '^antt' | head -c 300)"; exit 1; }; echo "waits: the step after $((ones-1)) steps has no outcome yet"; at=$((ones-1));; esac
write "$at"
timeout 100 ./run.sh nf src/Looking.antt the_place 2>&1 | grep -v 'note:' | short | head -c 2500; echo
[ -n "$STATE" ] && timeout 100 ./run.sh nf src/Looking.antt the_state 2>&1 | grep -v 'note:' | short | head -c 6000; echo
