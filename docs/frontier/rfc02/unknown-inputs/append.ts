// At the first site the length is still that of the source. At the
// second, both header reads and the five arguments of copyto! matter.
import { number, id } from "./input";
import { Path, trace } from "./tape";

export function build() {
  const steps = trace(`example image ${number} 2 3 9 [ second ]`, 4000);
  const start = "call w g v.front.p u.front.p";
  const prefix = (post: string) => new Path(steps, 0, start, post)
    .read("tuple (len ys)", "size_is u ys w.heap before");
  const fail = prefix("P");
  fail.skip(fail.at("call _growend!"));
  const path = prefix("λ s. s ≡ got_back_in image (resources w b) g (vector_at v.front.p)")
    .call("_growend!", "", `let r₁ = rest_of @ in let f₁ = frame_of @ in
let (k₁, e₁) = entered (resources r₁ w) a f₁ ${id("_growend!")} [ vector_at v.front.p, i (len ys) ] unit (cont r₁ f₁) in
let # = got_back_in image (resources r₁ a) f₁ unit in
hop (1 + k₁) @ # post (more_moves 1 k₁ @ ∙ e₁) (`)
    .read("tuple (len xs + len ys)", "size_at (waiting v old) xs a.heap (len xs + len ys) d")
    .word(["+", 2], "len xs + 1", "pos")
    .read("tuple (len ys)", "size_is u ys a.heap after")
    .call("copyto!", "", `let r₂ = rest_of @ in let f₂ = frame_of @ in
let (k₂, e₂) = entered r₂ b f₂ ${id("copyto!")} [ vector_at v.front.p, i (len xs + 1), vector_at u.front.p, i 1, i (len ys) ]
      (vector_at v.front.p) (fill r₂ f₂ v u xs ys old count d after dest source) in
let # = got_back_in image (resources r₂ b) f₂ (vector_at v.front.p) in
hop (1 + k₂) @ # post (more_moves 1 k₂ @ ∙ e₂) (`)
    .finish(steps.length);
  return `from Prim.Native.Nat use ℕ, ◌+◌, ◌<◌, ◌^◌
from std.List use List, [], ◌∷◌
from std.Option use some
from std.Path use ap, refl, ◌≡◌, ◌∙◌
from julia.State use Cell, Frame, Ref, State
from julia.Lists use len, join
from julia.Rows use unit
from unknown.BaseCalls use hop, Reaches
from unknown.Arrays use tuple
from unknown.Common use moved, fn, i, more_moves, sub, add
from unknown.CopyTail use fill, waiting, out
from unknown.Growth use Back, entered
from unknown.History use resources
from unknown.Local use Rest, calls_in, got_back_in, with_heap, rest_of, frame_of
from unknown.PushImage use image
from unknown.Reads use after_read, after_value, reading, todo
use unknown.Room as R
from unknown.Vector use length, vector_at
from unknown.Windows use View, Has, With_size, cap, capacity, size_is, size_at
use unknown.Capacity as C

abbrev pub call : Rest → Frame → Ref → Ref → State
call w g p q = calls_in image w g (fn ${number}) [ vector_at p, vector_at q ]

pub through : (w : Rest) (g : Frame) (v u : View) (ys : List ℕ) (P : State → Type 0)
    → Has u ys w.heap
    → ((r : Rest) (f : Frame) → Reaches (moved 1 (R.call (resources r w) f v.front.p (len ys))) P)
    → Reaches (${start}) P
through w g v u ys P before cont =
${fail.end("hop 1 @ _ post refl (cont (rest_of @) (frame_of @))")}

pub append : (w a : Rest) (g : Frame) (v u : View) (xs ys : List ℕ) (old : List Cell)
    → len old ≡ len ys → With_size (waiting v old) xs (len xs + len ys) a.heap
    → Has u ys w.heap → Has u ys a.heap → C.valid (cap v (join xs ys)) → C.valid (cap u ys)
    → ((r : Rest) (f : Frame) → Back r a f unit (R.call (resources r w) f v.front.p (len ys)))
    → Back w (with_heap (out v xs ys a.heap) a) g (vector_at v.front.p) (${start})
append w a g v u xs ys old count d before after dest source cont =
  let b = with_heap (out v xs ys a.heap) a in
  let small : len xs + len ys < 2 ^ 63 = omega (capacity v (join xs ys), length xs ys) in
  let pos : add (sub (len xs + len ys) (len ys)) 1 ≡ len xs + 1 = grind in
${path}
`;
}
