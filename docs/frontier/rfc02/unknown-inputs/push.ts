// Only the store and the call site are specific to push!.
import { number, id } from "./input";
import { Path, trace } from "./tape";

export function build() {
  const fast = trace(`example image ${number} 2 3 6 [ i 12 ]`, 600);
  const start = `calls_in image w g (fn ${number}) [ vector_at v.front.p, i y ]`;
  const post = "λ s. s ≡ got_back_in image (resources w (with_heap (pushed v xs y u.heap) u)) g (vector_at v.front.p)";
  const path = new Path(fast, 0, start, post)
    .call("_growend!", "", `let r₁ = rest_of @ in let f₁ = frame_of @ in
let (k₁, e₁) = entered (resources r₁ w) (with_heap heap u) f₁ ${id("_growend!")} [ vector_at v.front.p, i 1 ] unit (cont r₁ f₁) in
let # = got_back_in image (resources r₁ (with_heap heap u)) f₁ unit in
hop (1 + k₁) @ # post (more_moves 1 k₁ @ ∙ e₁) (`)
    .read("tuple (suc (len xs))", "size_at v xs heap (suc (len xs)) r")
    .read("element_at v.mem.p (offset v)", "mem_at v xs heap (suc (len xs)) r")
    .move("look", "after_value @ (element_at v.mem.p (slot v (len xs)))",
       "point_at v xs @ r.1 (suc (len xs)) (len xs) fit dec inside")
    .move("look", "doing @ (storing v.mem.p (slot v (len xs)) y)", "save_end v xs @ r.1 y room")
    .finish(fast.length);
  const prefix = new Path(fast, 0, start, "P");
  prefix.skip(prefix.at("call _growend!"));
  return `from Prim.Native.Nat use ℕ, suc, ◌<◌, ◌^◌, ◌+◌
from std.List use List, [], ◌∷◌
from std.Option use some
from std.Path use refl, ◌≡◌, ◌∙◌
from julia.State use Frame, State
from julia.Lists use len
from julia.Rows use unit
from unknown.BaseCalls use hop, Reaches
from unknown.Arrays use tuple, storing
from unknown.Common use moved, fn, i, more_moves, sub
from unknown.Growth use Back, entered
from unknown.History use carried, resources
from unknown.Local use Rest, calls_in, got_back_in, with_heap, rest_of, frame_of
from unknown.Memories use element_at
from unknown.PushImage use image
from unknown.Reads use after_read, after_value, reading, todo, doing
from unknown.Room use call
from unknown.Vector use vector_at
from unknown.Windows use View, Has, cap, capacity, offset, slot, point_at, save_end, sized, resized, mem_at, size_at, pushed
use unknown.Capacity as C

pub through : (w : Rest) (g : Frame) (v : View) (y : ℕ) (P : State → Type 0)
    → ((r : Rest) (f : Frame) → Reaches (moved 1 (call (carried r w) f v.front.p 1)) P)
    → Reaches (${start}) P
through w g v y P cont =
${prefix.end("hop 1 @ _ post refl (cont (rest_of @) (frame_of @))")}

pub push : (w u : Rest) (g : Frame) (v : View) (xs : List ℕ) (y : ℕ)
    → Has v xs u.heap → C.valid (cap v xs) → 0 < len v.spare
    → ((r : Rest) (f : Frame) → Back r (with_heap (sized v (suc (len xs)) u.heap) u) f unit (call (resources r w) f v.front.p 1))
    → Back w (with_heap (pushed v xs y u.heap) u) g (vector_at v.front.p) (${start})
push w u g v xs y h valid room cont =
  let fit : cap v xs < 2 ^ 63 = omega in
  let dec : sub (suc (len xs)) 1 ≡ len xs = omega (capacity v xs) in
  let inside : slot v (len xs) < cap v xs = omega (capacity v xs) in
  let heap = sized v (suc (len xs)) u.heap in
  let r = resized v xs u.heap (suc (len xs)) h in
${path}
`;
}
