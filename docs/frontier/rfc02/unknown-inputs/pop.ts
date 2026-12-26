// The last element is read and then visited once by _deleteend!.
// The probes give the distances. Popping supplies the proofs at each cut.
import { code, number } from "./input";
import { Path, trace } from "./tape";
import { fail } from "./terms";

export function build() {
  const nonempty = trace(`example image ${number} 2 3 6 []`, 800);
  const empty = trace(`example image ${number} 1 0 3 []`, 100, 10);
  const literal = code.flatMap(line => [...line.matchAll(/lit \(ref String \(start (\d+)\)\)/g)]);
  if (literal.length !== 1) fail("expected one string literal for the empty vector");
  const start = "calls_in image w g (fn pop_id) [ vector_at v.front.p ]";
  const post = "λ s. s ≡ got_back_in image (with_heap (sized v k w.heap) w) g (i x)";
  const size = (p: Path) => p.read("tuple n", "size_is v xs w.heap has");
  const last = (p: Path) => size(p)
    .test(true, "t.within")
    .read("element_at v.mem.p (offset v)", "mem_is v xs w.heap has")
    .move("look", "after_value @ (element_at v.mem.p (slot v k))", "point_at v xs @ has.1 n k (omega) t.prev t.inside");
  const path = new Path(nonempty, 0, start, post);
  size(path).test(false, "t.nonempty");
  last(size(path)).move("look", "after_value @ (i x)", "fetch v ys x @ has");
  size(path)
    .test(false, "t.enough", ["<", 2])
    .word(["-", 2], "k", "t.prev")
    .word(["+", 2], "n", "t.next")
    .test(true, "t.ge", ["<=", 2])
    .test(false, "t.lt", ["<", 2]);
  const success = last(path)
    .move("look", "after_value @ unit", "unset v ys x @ has refl")
    .test(true, "t.done", ["==", 2])
    .finish(nonempty.length);

  // Stop before unwinding so the caller can still catch ArgumentError.
  const depth = empty.reduce((n, s) => n + (s.tag === 1 ? 1 : s.tag === 2 ? -1 : 0), 0);
  const failure = new Path(empty, 0, start, "Throws image w g error")
    .read("tuple 0", "size_is v [] w.heap has")
    .skip(empty.length - 1)
    .end(`(0, (upto ${depth} (task_of @).stack, refl, refl, refl))`);

  return `from Prim.Native.Nat use ℕ
from std.Bool use false, true
from std.List use List, [], ◌∷◌
from std.Option use some
from std.Path use ap, refl, ◌≡◌
use julia.Known as K
from julia.Lists use join, len, upto
from julia.Rows use unit
from julia.State use Frame, Map, Obj, Ref, State, Val, empty, more, ref, start, struct
from unknown.Arrays use tuple
from unknown.BaseCalls use Reaches, hop
from unknown.Common use fn, i, moved
from unknown.Flat use Back_in
from unknown.Local use Rest, calls_in, got_back_in, task_of, with_heap
from unknown.Memories use element_at
from unknown.Paths use Throws
from unknown.Popping use fetch, shorten, tests, unset
from unknown.PushImage use image
from unknown.Reads use after_read, after_test, after_value, reading, todo
from unknown.Vector use vector_at
from unknown.Windows use Holds, Same, mem_is, offset, point_at, size_is, sized, slot

abbrev pub pop_id : ℕ
pop_id = ${number}

pub pop : (w : Rest) (g : Frame) (p : Ref) (ys : List ℕ) (x : ℕ) (keep : Ref → Type 0)
    → Holds p (join ys [ x ]) keep w.heap
    → (h : Map Obj) × Holds p ys keep h × Same keep w.heap h
      × Back_in image (with_heap h w) g (i x) (calls_in image w g (fn pop_id) [ vector_at p ])
pop w g p ys x keep (v, eq, has, apart, fit) =
  let xs = join ys [ x ] in let n = len xs in let k = len ys in
  let t = tests v ys x fit in
  let kept = shorten v ys x keep w.heap has apart fit in
  rw (← eq) (sized v k w.heap, kept.0, kept.1,
${success})

abbrev pub error : Val
error = struct K.ArgumentError (more (ref K.String (start ${literal[0]![1]})) empty)

pub pop_empty : (w : Rest) (g : Frame) (p : Ref) (keep : Ref → Type 0)
    → Holds p [] keep w.heap
    → Reaches (calls_in image w g (fn pop_id) [ vector_at p ]) (Throws image w g error)
pop_empty w g p keep (v, eq, has, apart, fit) = rw (← eq) (
${failure})
`;
}
