// Replay the known predicate, and splice in the existing write,
// iteration, resize and sizehint! rules at their actual call sites.
import { id, image, number } from "./input";
import { Path, trace, find } from "./tape";
import { fail } from "./terms";

export function build() {
  const probe = (n: number) => trace(`example image ${number} 2 ${n} 6 []`, 3500);
  const full = probe(2), empty = probe(0);
  const site = (pc: number, from = 0, steps = full) => find(steps, from, ["filter", pc]);
  const start = site(1), first = site(15), second = site(15, first+1), out = site(40);
  const event = /adds filter‹array·jl:3043›,\s+-- (\d+)/.exec(image)?.[1] ?? fail("missing filter method");
  const width = full[find(full, out, "ret filter")]!.pc;
  const slots = `(uncells 8 (frame_of @).slots) (vals_of ${width} @)`;

  function call(p: Path, pc: number, callee: string, args: string, value: string, why: string, result: string) {
    const k = p.at(["filter", pc]);
    return p.skip(k).resume(site(pc+1, k, p.steps), `let r${pc} = rest_of @ in let f${pc} = frame_of @ in
${why.replaceAll("$r", "r"+pc).replaceAll("$f", "f"+pc)}
let (m${pc}, e${pc}) = entered r${pc} ${result} f${pc} ${id(callee)} [ ${args} ] ${value} run${pc} in
let # = got_back_in image (resources r${pc} ${result}) f${pc} ${value} in
hop (1 + m${pc}) @ # post (more_moves 1 m${pc} @ ∙ e${pc}) (`);
  }

  function finish() {
    const p = new Path(full, out, "exit a ys d c", "Done ys")
      .word(["-",2], "len ys", "prev");
    call(p, 44, "resize!", "vector_at p, i (len ys)", "(vector_at p)",
      "let (b, free, held, same₁, run44) = shrink $r $f p ys n names ready in", "b")
      .read("tuple (len ys)", "header_length p ys names b held");
    call(p, 48, "sizehint!", "vector_at p, i (len ys)", "(vector_at p)",
      `let kept : Same names w.heap b.heap = λ q t. same₁ q t ∙ same q t in
let (z, fresh, answer, same₂, run48) = trim $r $f p ys names held free (still_live names w b live kept) in`, "z");
    return p.end(`(${full.length - site(49)}, (z, fresh, answer, (λ q t. same₂ q t ∙ kept q t), refl))`);
  }

  function round(last: boolean) {
    const k = last ? second : first, tail = last ? "[]" : "(y ∷ rest)";
    const p = new Path(full, k, "head a ys k x d c", `Done (select (take_if ys x) ${tail})`);
    call(p, 20, "setindex!", "vector_at p, i x, i (suc (len ys))", "(vector_at p)",
      "let (b, active, same₁, run20) = store $r $f p ys x n names ready (omega) in", "b")
      .move(["ifelse",3], "after_value @ (i (suc (len (take_if ys x))))",
         "ap (after_value @) (choose ys x (omega))")
      .let("kept : Same names w.heap b.heap = λ q t. same₁ q t ∙ same q t")
      .let("source = intact v xs keep w h b.heap kept");
    const value = last ? "unit" : "(I.pair y (suc (suc (suc k))))";
    const why = last ? `let eq : suc k ≡ len xs = omega in
let run34 = subst (λ j. Back $r $r $f unit (calls_in image $r $f (fn ${id("iterate")}) [ vector_at v.front.p, i (suc j) ]))
  (sym eq) (I.last $r $f v xs source fit) in` :
      `let earlier = (front xs k x (y ∷ rest) suffix).1 in
let at = (front xs (suc k) y rest earlier).0 in
let run34 = I.next $r $f v xs (suc k) y source fit (omega) at in`;
    call(p, 34, "iterate", "vector_at v.front.p, i (suc (suc k))", value, why, "r34")
      .skip(last ? out : second);
    const next = last ? `finish b (take_if ys x) ${slots} (omega (progress ys x)) active kept`
      : `rounds rest y b (take_if ys x) (suc k) ${slots}
    earlier (omega) (omega (progress ys x)) active kept`;
    return `rounds ${tail} x a ys k d c suffix count le ready same =
${p.end(next)}`;
  }

  function initial(zero: boolean) {
    const steps = zero ? empty : full;
    const p = new Path(steps, 0, "call w g v.front.p", "Done (select [] xs)")
      .read("tuple n", "size_is v xs w.heap h")
      .move("make", "doing @ (making n)", "reserving @ n refl valid_n");
    call(p, 10, "iterate", "vector_at v.front.p", zero ? "unit" : "(I.pair x 2)",
      zero ? "let run10 = I.none_left $r $f v xs source fit count in"
        : "let run10 = I.first $r $f v xs x source fit (omega) (front xs 0 x tail suffix).0 in", "r10")
      .skip(zero ? site(40,0,empty) : first);
    const next = zero ? `subst (λ l. Reaches @ (Done (select [] l))) (sym suffix) (finish initial_ [] ${slots} (omega) ready same)`
      : `subst (λ l. Reaches @ (Done (select [] l))) (sym suffix) (rounds tail x initial_ [] 0 ${slots} suffix (omega) (omega) ready same)`;
    return `start_loop ${zero ? "[]" : "(x ∷ tail)"} suffix =
    let count = ap len suffix in
${p.end(next).replace(/^/gm, "  ")}`;
  }

  return `from Prim.Native.Nat use ℕ, suc, ◌+◌, ◌<◌, ◌≤◌, ◌^◌
from native.Bool use eqb
from std.Bool use Bool, cond, true, false
from std.List use List, [], ◌∷◌
from std.Option use some, none
from std.Logic use inr
from std.Path use ap, refl, sym, subst, ◌≡◌, ◌∙◌
from julia.Lists use from, join, len, set, nth
from julia.Maps use get
from julia.Rows use unit
from julia.State use Frame, Ref, State
from unknown.Arrays use tuple
from unknown.BaseCalls use Reaches, hop
from unknown.Builder use still_live
use unknown.Capacity as C
from unknown.Common use add, fn, i, moved, more_moves, sub
from unknown.Concat use Pair, added, intact, protect
from unknown.FilterFacts use Buffer, begin, even, front, progress, select, shrink, store, take_if
from unknown.Growth use Back, Free, Live, entered
from unknown.Hint use trim
from unknown.History use resources
use unknown.IterVector as I
from unknown.Local use Cells, Rest, calls_in, cells, frame_of, got_back_in, method_at, rest_of, state_at_in, uncells, vals_of
from unknown.Prepare use making, reserving
from unknown.PushImage use image
use unknown.RangeFacts as A
from unknown.Reads use after_read, after_value, doing, reading, todo
from unknown.Vector use one_longer, vector_at
from unknown.Windows use Has, Holds, Same, View, cap, capacity, size_is

abbrev pub call : Rest → Frame → Ref → State
call w g p = calls_in image w g (fn ${number}) [ vector_at p ]

header_length : (p : Ref) (ys : List ℕ) (keep : Ref → Type 0) (w : Rest) → Holds p ys keep w.heap
    → elim (get p w.heap) [ none ↦ none | some o ↦ nth o.cells 1 ] ≡ some (some (tuple (len ys)))
header_length p ys keep w (v, e, h, apart, fit) = rw (← e) (size_is v ys w.heap h)

choose : (ys : List ℕ) (x : ℕ) → suc (len ys) < 2 ^ 63
    → cond (eqb (cond (cond (even x) true false) 1 0) 0) (i (suc (len ys))) (i (add (suc (len ys)) 1))
      ≡ i (suc (len (take_if ys x)))
choose ys x small = go (even x)
  where
    go : (b : Bool) → cond (eqb (cond (cond b true false) 1 0) 0) (i (suc (len ys))) (i (add (suc (len ys)) 1))
        ≡ i (suc (len (cond b (join ys [ x ]) ys)))
    go false = refl
    go true = ap i (omega (one_longer ys x))

mod _ (w : Rest) (g : Frame) (v : View) (xs : List ℕ) (keep : Ref → Type 0) where
  abbrev n : ℕ
  n = len xs
  abbrev names : Ref → Type 0
  names = protect v keep
  abbrev initial_ : Rest
  initial_ = A.initial w n
  abbrev p : Ref
  p = (A.view w n).front.p
  abbrev Done : List ℕ → State → Type 0
  Done ys s = (a : Rest) × Free a × Holds p ys names a.heap × Same names w.heap a.heap
    × (s ≡ got_back_in image (resources w a) g (vector_at p))

  abbrev frame : Rest → Rest
  frame a = resources (rest_of (moved ${start} (call w g v.front.p))) a
  abbrev exit : Rest → List ℕ → Cells 8 → Cells ${width} → State
  exit a ys d c = state_at_in image (frame a) (method_at image ${event}) ${full[out]!.pc}
    (set (set (cells 8 d) 4 (some (vector_at p))) 5 (some (i (suc (len ys))))) (cells ${width} c)
  abbrev head : Rest → List ℕ → ℕ → ℕ → Cells 8 → Cells ${width} → State
  head a ys k x d c = state_at_in image (frame a) (method_at image ${event}) ${full[first]!.pc}
    [ some (fn ${id("filter")}), some (fn ${id("iseven")}), some (vector_at v.front.p),
      some (I.pair x (suc (suc k))), some (vector_at p), some (i (suc (len ys))), d.1.1.1.1.1.1.0, d.1.1.1.1.1.1.1.0 ]
    (set (cells ${width} c) 8 (some (vector_at v.front.p)))

  mod _ (h : Has v xs w.heap) (fit : C.valid (cap v xs)) (live : Live names w) (valid_n : C.valid n) where
    finish : (a : Rest) (ys : List ℕ) (d : Cells 8) (c : Cells ${width})
        → len ys ≤ n → Buffer a p ys n names → Same names w.heap a.heap
        → Reaches (exit a ys d c) (Done ys)
    finish a ys d c le ready same =
      let prev : sub (suc (len ys)) 1 ≡ len ys = omega in
${finish().replace(/^/gm,"    ")}

    rounds : (tail : List ℕ) (x : ℕ) (a : Rest) (ys : List ℕ) (k : ℕ) (d : Cells 8) (c : Cells ${width})
        → from k xs ≡ x ∷ tail → suc k + len tail ≡ n → len ys ≤ k
        → Buffer a p ys n names → Same names w.heap a.heap
        → Reaches (head a ys k x d c) (Done (select ys (x ∷ tail)))
${round(true).replace(/^/gm,"    ")}
${round(false).replace(/^/gm,"    ")}

    mod _ (ready : Buffer initial_ p [] n names) (same : Same names w.heap initial_.heap) where
      source : Has v xs initial_.heap
      source = intact v xs keep w h initial_.heap same

      start_loop : (ys : List ℕ) → xs ≡ ys → Reaches (call w g v.front.p) (Done (select [] xs))
${initial(true).replace(/^/gm,"      ")}
${initial(false).replace(/^/gm,"      ")}

pub whole : (w : Rest) (g : Frame) (q : Ref) (xs : List ℕ) (keep : Ref → Type 0)
    → Holds q xs keep w.heap → Free w → Live keep w
    → (a : Rest) × (p : Ref) × Free a × Pair p q (select [] xs) xs keep a.heap
      × Same keep w.heap a.heap × Back w a g (vector_at p) (call w g q)
whole w g q xs keep (v, eq, h, apart, fit) free live =
  let names = protect v keep in let here = added v xs keep w h live in
  let valid_n : C.valid (len xs) = omega (capacity v xs) in
  let (ready, same) = begin w (len xs) names valid_n free here in
  let (k, (a, fresh, result, kept, run)) =
        start_loop w g v xs keep h fit here valid_n ready same xs refl in
  rw (← eq) (a, (A.view w (len xs)).front.p, fresh,
    ((v, refl, intact v xs keep w h a.heap kept, apart, fit), result),
    (λ r t. kept r (inr (inr t))), (k, run))
`;
}
