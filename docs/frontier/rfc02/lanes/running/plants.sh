#!/bin/bash
# Each of these edits makes the claim false, so the check has to refuse it. It works on copies.
cd "$(dirname "$0")" || exit 1; bad=0
plant() { # NAME FILE SED-EDIT
  local w=.state/plant; rm -rf $w; mkdir -p $w; cp -r src specs proofs common.sh prove.sh $w/
  sed -i "$3" "$w/$2"; if cmp -s "$2" "$w/$2"; then echo "NOT PLANTED $1"; bad=1; return; fi
  if "$w/prove.sh" > "$w/out" 2>&1; then echo "ACCEPTED    $1"; bad=1; else echo "refused     $1: $(grep -m1 -E '^error' "$w/out" | cut -c1-110)"; fi
}
plant "Mul adds" src/lib.rt 's/f(a, q) \* f(b, q)),/f(a, q) + f(b, q)),/'
plant "Mul reads b twice" src/lib.rt 's/f(a, q) \* f(b, q)),/f(b, q) * f(b, q)),/'
plant "MulAdd rounds a * (b + c)" src/lib.rt 's/f(a, q) \* f(b, q) + f(c, q)/f(a, q) * (f(b, q) + f(c, q))/'
plant "a neighbour's lane" src/lib.rt 's/u(a, q) + m/u(a, 0) + m/'
plant "one vector too many" src/lib.rt 's/while \$k < \$n/while $k <= $n/'
plant "a step of 16 lanes" src/lib.rt 's/\$k += L; }/$k += L + L; }/'
plant "the contract claims one lane more" specs/Lib.antt 's/l < m → allowed/l ≤ m → allowed/'
plant "the contract claims too much is kept" specs/Lib.antt 's/m ≤ l → cell new/m ≤ l + 1 → cell new/'
plant "the contract leaves NaN bits in" specs/Lib.antt 's/float g x y z r = .*/float g x y z r = f64.from_bits r ≡ g x y z/'
plant "a false lemma" proofs/Vector.antt 's/^  before : (l : ℕ) → l < q →/  before : (l : ℕ) → l ≤ q →/'
exit $bad
