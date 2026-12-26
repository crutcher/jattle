// Both _growend! and _growend_internal! run here. Only name the new
// Memory after its allocation. A move within the old one also runs
// the loop that unsets its previous contents.
import { number, id } from "./input";
import { Path, trace, find } from "./tape";

const imports = `from Prim.Native.Nat use ℕ, ◌<◌, ◌^◌, ◌+◌, ◌≤◌, ◌*◌, ◌/◌, ◌-◌
from native.Bool use ltb
from std.Bool use true, false
from std.List use List, [], ◌∷◌
from std.Option use some
from std.Path use ap, refl, ◌≡◌, ◌∙◌
from julia.State use Frame, State
from julia.Lists use len
from julia.Bits use sdiv
from julia.Rows use unit
from unknown.BaseCalls use hop, Reaches
from unknown.Arrays use tuple
from unknown.Common use moved, fn, i, more_moves
from unknown.Growth use Back, measure, need, choose, divide, fits, request, tests, split_at, four, same_item, same_mem, to_front, other_mem, entered, ticket, Free
from unknown.Local use Rest, calls_in, got_back_in, with_heap, rest_of, frame_of, vals_of
from unknown.Memories use element_at
from unknown.Objects use fresh
from unknown.Prepare use reserve, Refused, refused, denied, fresh_memory, making, reserving, moved_to, into, copy_run, old_ref, resized_eq
from unknown.PushImage use image
from unknown.Reads use after_read, after_value, after_test, reading, todo, doing
from unknown.Relocate use Target, linked, copied
from unknown.Vector use vector_at
from unknown.Windows use View, Has, cap, capacity, offset, mem_is, size_is, sized
use unknown.Capacity as C
use unknown.Unset as U
use unknown.Windows as W
`;

const start = `calls_in image w g (fn ${number}) [ vector_at v.front.p, i delta ]`;
const args = `(w : Rest) (g : Frame) (v : View) (xs : List ℕ) (delta : ℕ)
    → Has v xs w.heap → C.valid (cap v xs) → fits v xs delta`;

export function build() {
  const sample = (o: number, n: number, m: number) => trace(`example image ${number} ${o} ${n} ${m} [ i 1 ]`, 3000);
  const fast = sample(2, 3, 6), slow = sample(0, 0, 0), close = sample(5, 3, 8), shift = sample(9, 2, 11);
  const end = "(with_heap (sized v (len xs + delta) w.heap) w)";
  const p = common(new Path(fast, 0, start, `λ s. s ≡ got_back_in image ${end} g unit`), false)
    .word(["+",2], "len xs + delta", "a.more");
  return imports + `
pub spare : ${args} → delta ≤ len v.spare
    → Back w ${end} g unit (${start})
spare w g v xs delta h valid fit room =
  let a = tests v xs delta valid fit in
  let tail : ltb (len v.spare) delta ≡ false = grind in
${p.finish(fast.length)}
${over(slow)}
${expand(slow, "short", true)}
${expand(slow, "short")}
${expand(close, "close", true)}
${expand(close, "close")}
${expand(shift, "far")}`;
}

function common(p: Path, slow: boolean) {
  return p.test(true, "a.nonnegative")
    .read("element_at v.mem.p (offset v)", "mem_is v xs w.heap h")
    .read("tuple (len xs)", "size_is v xs w.heap h")
    .move("look", "after_value @ (i (cap v xs))", "measure v xs @ h")
    .test(slow, "need v xs delta valid fit ∙ tail");
}

// The signed shift evaluates both operands of ifelse. Prove the taken
// branch, then normalize its value at the return from ifelse.
function over(steps: ReturnType<typeof trace>) {
  const name = "overallocation", start = `calls_in image w g (fn ${id(name)}) [ i m ]`;
  const path = new Path(steps, find(steps, 0, "call " + name), start,
    "λ s. s ≡ got_back_in image w g (i (C.capacity m))")
    .word(["-", 2], "C.digits m", "a.count")
    .word(["*", 2], "C.seven m", "a.times_seven")
    .move(["div", 2], "after_value @ (i (C.shift m))", "divide @ (C.seven m) 8 (C.shift m) (C.fits_div (C.seven m)) a.div_seven")
    .test(true, "a.nonneg")
    .word(["ifelse", 3], "C.scale m", "a.shifted")
    .word(["*", 2], "C.triple m", "a.times_three")
    .move(["div", 2], "after_value @ (i (m / 8))", "divide @ m 8 (m / 8) (C.fits_div m) a.div_m")
    .word(["+", 2], "C.extra m", "a.sum_extra")
    .word(["-", 2], "2 ^ 63 - 1 - C.extra m", "a.subtract")
    .test(false, "a.overflow")
    .word(["+", 2], "C.capacity m", "a.sum")
    .finish(find(steps, 0, "ret " + name) + 1);
  return `
pub overallocation : (w : Rest) (g : Frame) (m : ℕ) → C.valid m
    → Back w w g (i (C.capacity m)) (${start})
overallocation w g m valid =
  let a = C.steps m valid in
${path}
`;
}

type Branch = "short" | "close" | "far";
function expand(steps: ReturnType<typeof trace>, branch: Branch, reject = false) {
  const shift = branch === "far";
  const base = shift ? "w" : "(reserve w (request v xs delta))";
  const location = shift ? "t.out.mem ≡ v.mem → cap t.out xs ≡ cap v xs" :
    "t.out.mem.p ≡ (fresh w (request v xs delta * 8)).p";
  const off = shift ? "to_front (len xs + delta)" : "offset v";
  const guard = {
    short: "offset v ≤ len xs + delta",
    close: "len xs + delta < offset v → offset v ≤ split_at (len xs + delta)",
    far: "split_at (len xs + delta) < offset v",
  }[branch];
  const end = `(with_heap (sized t.out (len xs + delta) (linked v xs ${base}.heap t)) ${base})`;
  const result = reject ? `Reaches (moved 1 (${start})) (Refused w)` :
    `(t : Target v xs ${base}.heap) → ${location} → offset t.out ≡ ${off}
    → Back w ${end} g unit (${start})`;
  const label = (reject ? "reject_" : "grow_") + branch;
  const signature = `
pub ${label} : ${args} → len v.spare < delta → ${guard}${shift ? "" :
    reject ? "\n    → 2 ^ 63 ≤ request v xs delta * 9" : "\n    → C.valid (request v xs delta) → Free w"}
    → ${result}
${label} w g v xs delta h valid fit empty ${branch === "close" ? "long " : ""}bound ${shift ? "t location length off" : reject ? "large" : "ok free t name off"} =
  let m = cap v xs in let o = offset v in let n = len xs in
  let a = tests v xs delta valid fit in
  let tail : ltb (len v.spare) delta ≡ true = grind in
  let room = request v xs delta in${shift ? "\n  let name = ap (λ x. x.p) location in\n  let size : o + n ≤ cap t.out xs = omega (capacity v xs) in" : ""}`;
  const post = reject ? "Refused w" : `λ s. s ≡ got_back_in image ${end} g unit`;
  const p = common(new Path(steps, reject ? 1 : 0, reject ? `moved 1 (${start})` : start, post), true)
    .read("element_at v.mem.p o", "mem_is v xs w.heap h")
    .move("look", "after_value @ (i m)", "measure v xs @ h")
    .word(["Checked·checked_add", 5], "n + delta", "a.more")
    .test(false, "a.first_sum")
    .test(false, "a.positive")
    .test(false, "a.first")
    .test(false, "a.last")
    .word(["Checked·checked_add", 5], "o + (n + delta)", "a.full")
    .test(false, "a.second_sum");
  if (branch === "short") p.test(false, "a.short bound");
  else {
    p.test(true, "a.long " + (shift ? "(omega)" : "long"))
      .move(["div", 2], "after_value @ (i (sdiv 64 (n + delta) 4))", "divide @ (n + delta) 4 (sdiv 64 (n + delta) 4) (four (n + delta)) refl")
      .test(shift, shift ? "a.far bound" : "a.close long bound");
  }
  if (shift) {
    p.move(["div", 2], "after_value @ (i (sdiv 64 (n + delta) 8))", "divide @ (n + delta) 8 (sdiv 64 (n + delta) 8) (C.fits_div (n + delta)) refl")
      .word(["+",2], "to_front (n + delta) + 1", "a.new_offset");
  } else {
    p.call("overallocation", "", `let w₁ = rest_of @ in let g₁ = frame_of @ in
let (k₁, e₁) = entered w₁ w₁ g₁ ${id("overallocation")} [ i m ] (i (C.capacity m)) (overallocation w₁ g₁ m valid) in
let # = got_back_in image w₁ g₁ (i (C.capacity m)) in
hop (1 + k₁) @ # post (more_moves 1 k₁ @ ∙ e₁) (`)
      .move(["ifelse",3], "after_value @ (i room)", "ap (after_value @) (choose (C.capacity m) (o + (n + delta)) (C.bounded m valid) fit)");
    if (reject) {
      p.skip(p.at("make"));
      return signature + "\n" + p.end("(0, (refl, refl, refused @ room refl large, denied @ room refl large))") + "\n";
    }
    p.move("make", "doing @ (making room)", "reserving @ room refl ok");
  }
  const r = shift ? "v.mem.p" : "(fresh w (room * 8)).p", j = shift ? "(to_front (n + delta))" : "o";
  p.let(`u = ${base}`).let(`b = ${r}`).let(`d = ${j}`)
    .move("look", "after_value @ (element_at b d)", "into v xs u.heap t @ b d refl name off")
    .let("h₂ = copied v xs u.heap t")
    .call("unsafe_copyto!", "", `let w₂ = rest_of @ in let g₂ = frame_of @ in
let copy = copy_run v xs u.heap t w₂ g₂ b d refl name off valid in
let (k₂, e₂) = entered w₂ (with_heap h₂ w₂) g₂ ${id("unsafe_copyto!")}
  [ element_at b d, element_at v.mem.p o, i n ] (element_at b d) copy in
let # = got_back_in image (with_heap h₂ w₂) g₂ (element_at b d) in
hop (1 + k₂) @ # post (more_moves 1 k₂ @ ∙ e₂) (`)
    .test(shift, shift ? "same_mem v.mem.p" : "other_mem (ticket w) v.mem.p (fresh_memory w v xs room h free)");
  if (shift) {
    p.skip(p.at(["_growend_internal!", 81]));
    p.resume(p.at(["_growend_internal!", 111]), `let w₃ = rest_of @ in
let old = moved_to v xs u.heap t v.mem location in
let (k₃, ds, vs, e₃) = U.clear w₃ v xs d (W.cells t.out xs) (U.slots_of @) (vals_of 124 @)
  old size t.fits (omega) (omega) in
let # = U.at111 w₃ v xs d ds vs in
hop k₃ @ # post e₃ (`);
  }
  p.read("element_at v.mem.p o", "old_ref v xs u.heap t")
    .test(true, "same_item v.mem.p o")
    .word(["+", 2], "n + delta", "a.more");
  const eq = "ap (λ h'. got_back_in image (with_heap h' u) g unit) (resized_eq v xs u.heap t b d (n + delta) name off)";
  return signature + "\n" + p.finish(steps.length, eq) + "\n";
}
