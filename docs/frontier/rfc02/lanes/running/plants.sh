#!/bin/bash
# Each of these edits makes a claim false, or leaves a gap in the proof, so the check has to refuse it. It works on copies.
# With an argument, only the faults whose names match it.
cd "$(dirname "$0")" || exit 1; bad=0; mkdir -p .state
only=${1:-.}
plant() { # NAME FILE SED-EDIT
  [[ $1 =~ $only ]] || return 0
  local w=$PWD/.state/plant; rm -rf "$w"; mkdir -p "$w/.state"; cp -r src specs proofs common.sh prove.sh "$w/"; ln -s "$PWD/.state/logic" "$w/.state/logic"
  sed -i "$3" "$w/$2"; if cmp -s "$2" "$w/$2"; then echo "NOT PLANTED $1"; bad=1; return; fi
  if "$w/prove.sh" > "$w/out" 2>&1; then echo "ACCEPTED    $1"; bad=1; else echo "refused     $1: $(grep -m1 -E '^error' "$w/out" | cut -c1-140)"; fi
}
plant "Mul reads b twice" src/lib.rt 's/f(a, q) \* f(b, q)),/f(b, q) * f(b, q)),/'
plant "Mul is said to add" specs/Lib.antt 's/^lane_of Mul _ _ _ = float λ x y _. mul/lane_of Mul _ _ _ = float λ x y _. add/'
plant "MulAdd computes a * (b + c)" src/lib.rt 's/f(a, q) \* f(b, q) + f(c, q)/f(a, q) * (f(b, q) + f(c, q))/'
plant "AddI reads another lane" src/lib.rt 's/u(a, q) + m/u(a, 0) + m/'
plant "one vector too many" src/lib.rt 's/while \$k < \$n/while $k <= $n/'
plant "a step of 16 lanes" src/lib.rt 's/\$k += L; }/$k += L + L; }/'
plant "as one function, a step of 16 lanes" src/once.rt 's/q += L;/q += L + L;/'
plant "as one function, a shift by m" src/once.rt 's/x >> s/x >> m/'
plant "one lane more is claimed" specs/Base.antt 's/l < m → allowed/l ≤ m → allowed/'
plant "one lane more is claimed to be kept" specs/Base.antt 's/m ≤ l → cell new l/m ≤ l + 1 → cell new l/'
plant "a NaN's bits are claimed" specs/Lib.antt 's/^float g x y z r = .*/float g x y z r = f64.from_bits r ≡ g x y z/'
plant "the model gets a round less" specs/Model.antt 's/asks in_c + 1)/asks in_c)/'
plant "the model reads a for c" specs/Model.antt 's/reading c l regs λ z/reading a l regs λ z/'
plant "a lemma is false" proofs/Turn.antt 's/^  pub before : (l : ℕ) → l < q/  pub before : (l : ℕ) → l ≤ q/'
plant "a hole" proofs/Lib.antt 's/^bits x fitting = .*/bits x fitting = ?hole/'
plant "an axiom" proofs/Lib.antt 's/^-- Some word is always allowed\./axiom cheat : (x : ℕ) → x ≡ 0\n/'
exit $bad
