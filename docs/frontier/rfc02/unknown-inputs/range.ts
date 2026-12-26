// The range constructor owns the loop below collect. The trace locates
// both allocations, each access and the return to the Julia wrapper.
import { image, number } from "./input";
import { fail } from "./terms";
import { find, Path, trace } from "./tape";

export function build() {
  const positive = trace(`start_in image ${number} [ i 2 ]`, 900);
  const empty = trace(`start_in image ${number} [ i 0 ]`, 600);
  const declaration = image.split("\n\n").find(s => s.startsWith("-- Vector{T}(r::AbstractRange{T})"));
  if (!declaration) fail("missing range constructor");
  const name = /^abbrev (.+) : S.Method/m.exec(declaration)![1]!;
  const at = image.split("\n").find(s => s.startsWith("  adds " + name + ","))?.split("-- ")[1];
  const code = declaration.split("code = [")[1]!.split("lines = [")[0]!;
  const size = [...code.matchAll(/  -- \d+$/gm)].length;
  const head = Number(/goto (\d+),/.exec(code)?.[1]);
  const saved = Number(/'iterate', ssa (\d+)/.exec(code)?.[1]);
  const type = Number(/^UnitRange′ = (\d+)/m.exec(image)?.[1]);
  if (!at || !size || !head || !saved || !type) fail("cannot find the constructor loop or range");
  const tops = positive.filter(s => s.fn === 0 && s.pc === head && s.tag === 5 && s.value === 10);
  if (tops.length !== 2) fail("expected two visits to the array constructor loop");
  const first = tops[0]!.at, second = tops[1]!.at;
  const branch = find(positive, 0, ["<=", 2]);
  const entry = positive.slice(0, find(positive, 0, "call length")).findLast(s => s.fn === 0 && s.pc === 1)?.at
    ?? fail("missing constructor frame");
  const start = `calls_in image w g (fn ${number}) [ i n ]`;

  function round(final: boolean) {
    const left = final ? "zero" : "(suc l)";
    const path = new Path(positive, final ? second : first,
      "head w g n k h d e c", "Result w n g keep");
    path.read("tuple (len xs)", "size_is a xs h held.0")
      .test(true, "inside")
      .read("element_at a.mem.p 0", "mem_is a xs h held.0")
      .move("look", "after_value @ (element_at a.mem.p k)",
        "point a xs @ held.0 (suc k) inside ∙ ap (λ j. after_value @ (element_at a.mem.p j)) dec")
      .move("look", "doing @ (storing a.mem.p k (suc k))", "save a xs @ held.0 k (suc k) (grind)")
      .word(["+", 2], "suc (suc k)", "inc")
      .let(`stop : cond (eqb (suc k) n) true false ≡ ${final} = grind`)
      .test(final, "stop", ["==", 2]);
    const tail = final
      ? path.finish(positive.length, "done w n g keep written _ free live fit (subst (λ j. Filled w n j 0 written) at_end next) refl")
      : path.word(["+", 2], "suc (suc k)", "inc").skip(second)
        .end(`rounds l w g keep n (suc k) written (some (i (suc k))) (some (i (suc k))) (vals_of ${size} @) free live fit (omega) next`);
    return `rounds ${left} w g keep n k h d e c free live fit amount held =
  let a = v w n in let xs = part k (suc ${left}) in
  let dec : sub (suc k) 1 ≡ k = omega in
  let inc : add (suc k) 1 ≡ suc (suc k) = omega in
  let inside : ltb (sub (suc k) 1) (len xs) ≡ true = grind (remaining k (suc ${left})) in
  let written = write a.mem.p k (suc k) h in
  let next = advance w n k ${left} h held in
${final ? "  let at_end : suc k ≡ n = omega in\n" : ""}${tail}`;
  }

  function enter(nonempty: boolean, denied: boolean) {
    const steps = nonempty ? positive : empty, count = nonempty ? "n" : "0";
    const path = new Path(steps, 0, start, `Result w ${count} g keep`);
    path.test(nonempty, "sign", ["<=", 2]);
    if (nonempty) path.word(["+", 2], "n", "length_eq");
    const make = path.at("make");
    if (denied) return path.skip(make).end(`let d = denied @ n refl large in
  (0, rejected w n g keep @ large (refl, refl, d.0, d.1))`);
    path.move(make, `doing @ (making ${count})`, `reserving @ ${count} refl ${nonempty ? "fit" : "(omega)"}`);
    if (!nonempty) return path.finish(empty.length,
      "done w 0 g keep (initial w 0).heap _ free live (omega) (begin w 0) refl");
    return path.test(false, "nonempty", ["<", 2]).skip(first)
      .end(`rounds (n - 1) w g keep n 0 (initial w n).heap none none (vals_of ${size} @)
  free live fit (grind) (subst (λ j. Filled w n 0 j (initial w n).heap) count_eq (begin w n))`);
  }

  return `from Prim.Native.Nat use ℕ, suc, zero, ◌+◌, ◌-◌, ◌*◌, ◌<◌, ◌^◌
from native.Bool use eqb, ltb
from native.Decide use dec_le
from std.Bool use Bool, cond, false, true
from std.List use [], ◌∷◌
from std.Option use some, none
from std.Path use ap, refl, subst, ◌∙◌, ◌≡◌
use julia.Known as K
from julia.State use Cell, Frame, Map, Obj, Ref, State, Val, empty, more, named, struct, typ
from julia.Lists use len, set
from unknown.Arrays use size_is, mem_is, point, save, storing, tuple
from unknown.BaseCalls use Reaches, hop
from julia.Rows use tuple_of
from unknown.Capacity use valid
from unknown.Common use add, at_most, fn, i, less, moved, sub
from unknown.Growth use Free, Live
from unknown.History use resources
from unknown.Local use Rest, Cells, cells, vals_of, calls_in, method_at, state_at_in, rest_of, with_heap
from unknown.Memories use element_at
from unknown.Objects use write
from unknown.Prepare use making
from unknown.RangeFacts use Filled, Result, advance, begin, denied, done, initial, part, rejected, remaining, reserving, v
from unknown.RangeImage use image
from unknown.Reads use after_read, after_test, after_value, doing, reading, todo
from unknown.Vector use vector_at
from unknown.WordSums use count

-- Keep the constructor's callers and its saved range. Only the heap
-- changes from one completed store to the next.
abbrev range : ℕ → Val
range n = struct (named ${type} (more (typ K.Int64) empty)) (more (i 1) (more (i n) empty))

abbrev head : Rest → Frame → ℕ → ℕ → Map Obj → Cell → Cell → Cells ${size} → State
head w g n k h d e c =
  let start = after_test (moved ${branch} (${start})) true in
  let active = resources (rest_of (moved ${entry-branch-1} start)) (with_heap h (initial w n)) in
  let self = typ (named 35 (more (typ K.Int64) (more (i 1) empty))) in
  state_at_in image active (method_at image ${at}) ${head}
    [ some self, some (range n), some (tuple_of [ K.Int64, K.Int64 ] [ i (suc k), i (suc k) ]), some (i (suc k)), some (vector_at (v w n).front.p), d, e ]
    (set (cells ${size} c) ${saved-1} (some (range n)))

rounds : (left : ℕ) (w : Rest) (g : Frame) (keep : Ref → Type 0) (n k : ℕ)
    (h : Map Obj) (d e : Cell) (c : Cells ${size})
    → Free w → Live keep w → valid n → k + suc left ≡ n → Filled w n k (suc left) h
    → Reaches (head w g n k h d e c) (Result w n g keep)
${round(true)}
${round(false)}

pub whole : (w : Rest) (g : Frame) (keep : Ref → Type 0) (n : ℕ)
    → Free w → Live keep w → n < 2 ^ 64
    → Reaches (${start}) (Result w (count n) g keep)
whole w g keep n free live word = by_sign (at_most 1 n) refl
  where
    positive : at_most 1 n ≡ true → Reaches (${start}) (Result w n g keep)
    positive sign =
      let length_eq : add 1 (sub n 1) ≡ n = omega in
      let nonempty : less n 1 ≡ false = grind in
      let count_eq : n ≡ suc (n - 1) = grind in
      elim (dec_le (2 ^ 63) (n * 9)) [
          yes large ↦
${enter(true, true).replace(/^/gm, "          ")}
        | no small ↦
          let fit : valid n = omega small in
${enter(true, false).replace(/^/gm, "          ")} ]
    by_sign : (b : Bool) → at_most 1 n ≡ b → Reaches (${start}) (Result w (count n) g keep)
    by_sign true sign =
      let yes_ : less 0 n ≡ true = grind in
      let e : count n ≡ n = rw yes_ refl in rw e (positive sign)
    by_sign false sign =
      let no_ : less 0 n ≡ false = grind in
      let e : count n ≡ 0 = rw no_ refl in rw e (
${enter(false, false).replace(/^/gm, "      ")})
`;
}
