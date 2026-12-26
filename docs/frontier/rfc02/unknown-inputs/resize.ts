// resize! branches before it calls either _deleteend! or _growend!.
// For deletion, replay two visits and use the iterator's distance to
// the end as the induction variable. For growth, expose the callee.
import { id, image, number } from "./input";
import { Path, find, trace } from "./tape";
import { fail } from "./terms";

export function build() {
  const probe = (n: string, end = 2) => trace(`example image ${number} 2 3 6 [ i ${n} ]`, 900, end);
  const cut = probe("1"), same = probe("3"), longer = probe("4"), bad = probe("18446744073709551615", 10);
  const del = "_deleteend!";
  const event = /adds _deleteend!‹[^\n]+-- (\d+)/.exec(image)?.[1] ?? fail("missing " + del);
  const literal = /\n#resize!#[^\n]+ = record \{[\s\S]*?lit \(ref String \(start (\d+)\)\)/.exec(image)?.[1] ?? fail("missing error string");
  const begin = find(cut, 0, [del, 32]), again = find(cut, begin + 1, [del, 32]);
  const out = find(cut, again, [del, 46]), width = cut[find(cut, out, "ret " + del)]!.pc;
  const size = (p: Path) => p.read("tuple m", "size_is v xs w.heap has");
  const root = "call w g v.front.p n";
  const done = "λ s. s ≡ got_back_in image (with_heap (sized v n w.heap) w) g (vector_at v.front.p)";
  const start = size(new Path(cut, 0, root, done))
    .test(false, "t.no_grow", ["<", 2]).test(false, "t.differs", ["==", 2])
    .test(false, "t.sign", ["<", 2]).word(["-", 2], "m - n", "t.delta");
  const shorter = size(start).test(false, "t.enough", ["<", 2])
    .word(["-", 2], "n", "t.new_size").word(["+", 2], "suc n", "t.next")
    .test(true, "t.ge", ["<=", 2]).test(false, "t.lt", ["<", 2]).skip(begin)
    .resume(out, `let r = rest_of @ in
let (k, (d, c, e)) = rounds (m - suc n) r v xs n n (slots @) (vals_of ${width} @) has fit (omega) in
let # = finish r v n d c in
hop k @ # post e (`).finish(cut.length);

  function visit(last: boolean) {
    const p = size(new Path(cut, last ? again : begin, "head w v xs n k d c", "Done w v n"))
      .let("prev : sub (suc k) 1 ≡ k = grind")
      .let("check : ltb (sub (suc k) 1) m ≡ true = grind")
      .test(true, "check")
      .read("element_at v.mem.p (offset v)", "mem_is v xs w.heap has")
      .move("look", "after_value @ (element_at v.mem.p (slot v k))", "point_at v xs @ has.1 (suc k) k (omega) prev (omega)")
      .move("look", "after_value @ unit", "unset v xs k @ has (omega) refl")
      .let("exit : cond (eqb (suc k) m) true false ≡ " + last + " = grind")
      .test(last, "exit", ["==", 2]);
    const tail = last ? p.skip(out).end(`(0, (slots @, vals_of ${width} @, refl))`) :
      p.let("inc : add (suc k) 1 ≡ suc (suc k) = grind").word(["+", 2], "suc (suc k)", "inc").skip(again)
       .end(`rounds left w v xs n (suc k) (slots @) (vals_of ${width} @) has fit (omega)`);
    return `rounds ${last ? "zero" : "(suc left)"} w v xs n k d c has fit remaining =
  let m = len xs in let size = capacity v xs in
  let small : m < 2 ^ 63 = omega in
${tail}`;
  }
  const equal = size(new Path(same, 0, "call w g v.front.p m", "λ s. s ≡ got_back_in image w g (vector_at v.front.p)"))
    .test(false, "lt", ["<", 2]).test(true, "eq", ["==", 2]).finish(same.length);
  const depth = bad.reduce((a,s) => a + (s.tag === 1 ? 1 : s.tag === 2 ? -1 : 0), 0);
  const negative = size(new Path(bad, 0, root, "Throws image w g error"))
    .test(false, "lt", ["<", 2]).test(false, "eq", ["==", 2]).test(true, "sign", ["<", 2])
    .skip(bad.length-1).end(`(0, (upto ${depth} (task_of @).stack, refl, refl, refl))`);
  const callee = (rest: string) => `calls_in image (${rest} r w) f (fn ${id("_growend!")}) [ vector_at v.front.p, i (n - len xs) ]`;
  const growth = callee("carried");
  const tail = longer.length - find(longer, 0, "ret _growend!") - 1;
  const prefix = size(new Path(longer, 0, root, "Site w g v xs n"))
    .test(true, "lt", ["<", 2]).word(["&", 2], "n - m", "delta m n gt small")
    .skip(find(longer, 0, "call _growend!")).end("(1, (rest_of @, frame_of @, refl, λ u. refl))");

  return `from Prim.Native.Nat use ℕ, suc, zero, ◌+◌, ◌-◌, ◌<◌, ◌≤◌, ◌^◌
from native.Bool use eqb, ltb
from std.Bool use Bool, cond, false, true
from std.List use List, [], ◌∷◌
from std.Option use some
from std.Path use ap, refl, ◌≡◌
use julia.Known as K
from julia.Lists use len, set, upto
from julia.Rows use unit
from julia.State use Frame, Map, Obj, Ref, State, Val, empty, more, ref, start, struct
from unknown.Arrays use tuple
from unknown.BaseCalls use Reaches, hop
from unknown.Capacity use valid
from unknown.Common use add, fn, i, less, moved, sub
from unknown.Flat use Back_in
from unknown.Growth use Back, entered
from unknown.History use carried, resources
from unknown.Local use Cells, Rest, calls_in, cells, frame_of, got_back_in, method_at, rest_of, state_at_in, task_of, uncells, vals_of, with_heap
from unknown.Memories use element_at
from unknown.Paths use Throws
from unknown.PushImage use image
from unknown.Reads use after_read, after_test, after_value, reading, todo
from unknown.Shrink use all, delta, keep_prefix, pair, range, tests, unset
from unknown.Vector use vector_at
from unknown.Windows use Has, Holds, Same, View, cap, capacity, mem_is, offset, point_at, size_is, sized, slot

abbrev pub resize_id : ℕ
resize_id = ${number}
abbrev pub call : Rest → Frame → Ref → ℕ → State
call w g p n = calls_in image w g (fn resize_id) [ vector_at p, i n ]

abbrev slots : State → Cells 9
slots s = uncells 9 (frame_of s).slots
abbrev finish : Rest → View → ℕ → Cells 9 → Cells ${width} → State
finish w v n d c = state_at_in image w (method_at image ${event}) ${cut[out]!.pc}
  (set (set (cells 9 d) 1 (some (vector_at v.front.p))) 4 (some (i n))) (cells ${width} c)
abbrev Done : Rest → View → ℕ → State → Type 0
Done w v n s = (d : Cells 9) × (c : Cells ${width}) × (s ≡ finish w v n d c)
abbrev head : Rest → View → List ℕ → ℕ → ℕ → Cells 9 → Cells ${width} → State
head w v xs n k d c =
  let ds = set (set (cells 9 d) 1 (some (vector_at v.front.p))) 4 (some (i n)) in
  state_at_in image w (method_at image ${event}) ${cut[begin]!.pc}
    (set ds 3 (some (pair (suc k)))) (set (cells ${width} c) 25 (some (range n (len xs))))

rounds : (left : ℕ) (w : Rest) (v : View) (xs : List ℕ) (n k : ℕ) (d : Cells 9) (c : Cells ${width})
    → Has v xs w.heap → valid (cap v xs) → suc k + left ≡ len xs
    → Reaches (head w v xs n k d c) (Done w v n)
${visit(true)}
${visit(false)}

shorter : (w : Rest) (g : Frame) (v : View) (xs : List ℕ) (n : ℕ)
    → Has v xs w.heap → valid (cap v xs) → n < len xs
    → Back_in image (with_heap (sized v n w.heap) w) g (vector_at v.front.p) (call w g v.front.p n)
shorter w g v xs n has fit lt =
  let m = len xs in
  let t = tests m n lt (omega (capacity v xs)) in
${shorter}

equal : (w : Rest) (g : Frame) (v : View) (xs : List ℕ) → Has v xs w.heap
    → Back_in image w g (vector_at v.front.p) (call w g v.front.p (len xs))
equal w g v xs has =
  let m = len xs in
  let lt : less m m ≡ false = grind in
  let eq : cond (eqb m m) true false ≡ true = grind in
${equal}

pub resize : (w : Rest) (g : Frame) (p : Ref) (xs : List ℕ) (n : ℕ) (keep : Ref → Type 0)
    → Holds p xs keep w.heap → n ≤ len xs
    → (h : Map Obj) × Holds p (upto n xs) keep h × Same keep w.heap h
      × Back_in image (with_heap h w) g (vector_at p) (call w g p n)
resize w g p xs n keep (v, name, has, apart, fit) ok = separate (ltb n (len xs)) refl
  where
    separate : (b : Bool) → ltb n (len xs) ≡ b → (h : Map Obj) × Holds p (upto n xs) keep h × Same keep w.heap h
      × Back_in image (with_heap h w) g (vector_at p) (call w g p n)
    separate true e =
      let kept = keep_prefix v xs n keep w.heap has apart fit ok in
      rw (← name) (sized v n w.heap, kept.0, kept.1, shorter w g v xs n has fit (grind))
    separate false e =
      let same : n ≡ len xs = grind in
      rw (same, all xs, ← name) (w.heap, (v, refl, has, apart, fit), λ q live. refl, equal w g v xs has)

abbrev pub error : Val
error = struct K.ArgumentError (more (ref K.String (start ${literal})) empty)
pub negative : (w : Rest) (g : Frame) (p : Ref) (xs : List ℕ) (n : ℕ) (keep : Ref → Type 0)
    → Holds p xs keep w.heap → 2 ^ 63 ≤ n → n < 2 ^ 64 → Reaches (call w g p n) (Throws image w g error)
negative w g p xs n keep (v, name, has, apart, fit) neg word =
  let m = len xs in let size = capacity v xs in
  let lt : less m n ≡ false = grind in
  let eq : cond (eqb n m) true false ≡ false = grind in
  let sign : less n 0 ≡ true = grind in
  rw (← name) (
${negative})

abbrev Site : Rest → Frame → View → List ℕ → ℕ → State → Type 0
Site w g v xs n s = (r : Rest) × (f : Frame) × (s ≡ moved 1 (${growth}))
  × ((u : Rest) → moved ${tail} (got_back_in image (resources (carried r w) u) f unit) ≡ got_back_in image (resources w u) g (vector_at v.front.p))

route : (w : Rest) (g : Frame) (v : View) (xs : List ℕ) (n : ℕ)
    → Has v xs w.heap → valid (cap v xs) → len xs < n → n < 2 ^ 63
    → Reaches (call w g v.front.p n) (Site w g v xs n)
route w g v xs n has fit gt small =
  let m = len xs in
  let lt : less m n ≡ true = grind in
${prefix}

pub through : (w : Rest) (g : Frame) (v : View) (xs : List ℕ) (n : ℕ) (P : State → Type 0)
    → Has v xs w.heap → valid (cap v xs) → len xs < n → n < 2 ^ 63
    → ((r : Rest) (f : Frame) → Reaches (moved 1 (${growth})) P)
    → Reaches (call w g v.front.p n) P
through w g v xs n P has fit gt small cont =
  let (k, (r, f, eq, back)) = route w g v xs n has fit gt small in
  hop k (call w g v.front.p n) (moved 1 (${growth})) P eq (cont r f)

pub grow : (w u : Rest) (g : Frame) (v : View) (xs : List ℕ) (n : ℕ)
    → Has v xs w.heap → valid (cap v xs) → len xs < n → n < 2 ^ 63
    → ((r : Rest) (f : Frame) → Back r u f unit (${callee("resources")}))
    → Back w u g (vector_at v.front.p) (call w g v.front.p n)
grow w u g v xs n has fit gt small cont =
  let (k, (r, f, eq, back)) = route w g v xs n has fit gt small in
  let (t, ran) = entered (carried r w) u f ${id("_growend!")} [ vector_at v.front.p, i (n - len xs) ] unit (cont (carried r w) f) in
  let post : State → Type 0 = λ s. s ≡ got_back_in image (resources w u) g (vector_at v.front.p) in
  hop k (call w g v.front.p n) (moved 1 (${growth})) post eq (
    hop t (moved 1 (${growth})) (got_back_in image (resources (carried r w) u) f unit) post ran (${tail}, back u))
`;
}
