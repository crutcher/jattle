# Two calls in one frame: notes of the proof

## Forecast (written before the first line of AnTT, 2026-12-25)

| File | Holds | Lines |
|---|---|---|
| `Code` | the language, Julia's order, the check | 130 |
| `Machine` | the walk of one activation, frames, the stack, the budget | 130 |
| `Walk` | walking ahead and joining later is running in order, both ways | 300 |
| `Sound` | what the machine answers is Julia's answer; the engine equals Julia's order | 200 |
| `Complete` | if all finish without error, some budget is enough | 250 |
| `Demo` | the examples, by computation | 130 |
| `Fork` | the tie to `Order` | 200, or left out |

Likeliest failure: `Complete`. It needs an induction on three things at once (depth of calls, elements left in the frame, code left after a stop). Second: `Fork` goes over the limit of 300 lines and is left out.
I expect the general code motion to be affordable, because putting an operation off is always right, and only doing one early needs a condition.
I expect point 2 of `RULE.md` to be too weak: a store *before* the first call is harmful too, since the fallback would do it twice.

---

## Result

`./run.sh check src` passes from nothing in 1.3 s: 18 files, 340 declarations, 3,106 lines, no hole, no axiom. `blocks/` is a copy of the library with `Order`, unchanged.

**A frame may hold several calls of one activation if no code that the block can reach writes.** The engine that runs frames, and Julia's order when they fall back, then *equals* Julia's order: the same answers, the same first error, the same memory, and it ends when Julia's order ends.
This holds for every block size, every budget, and every fair way to lay the calls out in the new frame. Whether a call needs an earlier answer decides only *which* frame it goes into.

### The statements, copied from the code

`Theorems`, for a body that passes the check; `n` bounds the depth of the calls in Julia's order, and any `n` from the budget on will do:

```
mod _ (body : Code) (passes : together body ≡ true) (b : ℕ) (L : Layout) (fair : Fair L) where

pub answers_are_right : (budget : ℕ) (xs : List (List ℕ)) (m m' : Mem) (vs : List ℕ)
    → by_frames body b L budget xs m ≡ answers vs m'
    → (m' ≡ m) × ((n : ℕ) → budget ≤ n → julia_all body n xs m ≡ gives vs m)

pub fallback_leaves_nothing : (budget : ℕ) (xs : List (List ℕ)) (m m' : Mem)
    → by_frames body b L budget xs m ≡ fallback m'
    → m' ≡ m

pub always_julia : (budget n : ℕ)
    → budget ≤ n
    → (xs : List (List ℕ)) (m : Mem) → engine body b L budget n xs m ≡ julia_all body n xs m

pub some_budget : (n : ℕ) (xs : List (List ℕ)) (m m' : Mem) (vs : List ℕ)
    → julia_all body n xs m ≡ gives vs m'
    → (k : ℕ) × ((budget : ℕ) → k ≤ budget → by_frames body (suc b) L budget xs m ≡ answers vs m)

pub frames_are_every_order : (budget : ℕ) (x : List ℕ) (m m' : Mem) (v : ℕ)
    → by_frames body b L budget [ x ] m ≡ answers [ v ] m'
    → (k : ℕ) (w : W body)
    → Run (Tasks body) (beginning body m (together_quiet body passes) x) k w
    → Stuck (Tasks body) w
    → (w.pool [] ≡ over (good v)) × (w.mem ≡ m)
```

`Sound` and `Complete` have the first four for every body that is only `quiet`, so also for Ackermann:

```
pub engine_is_julia : (body : Code) (b : ℕ) (L : Layout)
    → Fair L
    → quiet body ≡ true
    → (budget n : ℕ) → budget ≤ n
    → (xs : List (List ℕ)) (m : Mem) → engine body b L budget n xs m ≡ julia_all body n xs m

pub frames_answer : (body : Code) (b : ℕ) (L : Layout)
    → Fair L
    → quiet body ≡ true
    → (n : ℕ) (xs : List (List ℕ)) (m m' : Mem) (vs : List ℕ) → julia_all body n xs m ≡ gives vs m'
    → (k : ℕ) × ((budget : ℕ) → k ≤ budget → by_frames body (suc b) L budget xs m ≡ answers vs m)
```

`Check`: what passing adds. An activation stops at most once, so all its calls are in one frame:

```
pub one_frame : (c : Code)
    → together c ≡ true
    → (m : Mem) (e e' : Regs) (l : List Later) (k : Code) (m' : Mem)
    → walk m c e [] ≡ stops e' l k m'
    → (m₁ : Mem) (e₁ : Regs) → Done (walk m₁ k e₁ [])
```

`Depth`: Julia's depth-first order is one order of the forked program, and by `Order` it decides all others:

```
pub depth_first_is_an_order : (n : ℕ) (xs : List ℕ) (v : ℕ) (m' : Mem)
    → julia body n xs m ≡ gives v m'
    → (w : W body) × (k : ℕ) × (r : Run (Tasks body) (beginning xs) k w) × Stuck (Tasks body) w
      × only_asks same ℕ_discrete caller (act body) r
      × (w.pool [] ≡ over (good v))
      × (w.mem ≡ m)

pub every_order_is_julia : (n : ℕ) (xs : List ℕ) (v : ℕ) (m' : Mem)
    → julia body n xs m ≡ gives v m'
    → (k : ℕ) (w : W body) → Run (Tasks body) (beginning xs) k w
    → Stuck (Tasks body) w
    → (w.pool [] ≡ over (good v)) × (w.mem ≡ m)
```

A layout is a pair of functions: how the calls are laid out in the new frame, and how the answers are put back. It is fair if each answer comes back to its call (`Fair` in `Sides`).
`Layouts` proves three fair: side by side; all first calls before all second ones, as `tree.rt` does; and the last call first.

### The check, copied from `Code`

```
abbrev pub known : List Reg → List Later → Bool
known [] l = true
known (r ∷ rs) l = not (waits r l) && known rs l

abbrev pub early : Reg → Ins → List Later → Bool
early d i l = known (uses i) l && (not (waits d l) && not (wanted d l))

abbrev pub quiet : Code → Bool
quiet (ret r) = true
quiet (set d i k) = quiet k
quiet (call d rs k) = quiet k
quiet (store a v k) = false
quiet (branch c t u) = quiet t && quiet u

abbrev pub gather : List Later → Code → Bool
gather l (ret r) = true
gather l (set d i k) = cond (early d i l) (gather l k) (gather (put_off d i ∷ l) k)
gather l (call d rs k) = known rs l && gather (asked d [] ∷ l) k
gather l (store a v k) = false
gather l (branch c t u) = cond (known [ c ] l) (gather l t && gather l u) (ends t && ends u)

abbrev pub together : Code → Bool
together c = gather [] c
```

It is the general form, with code motion: an operation between the calls is done at once if it is `early`, and is put off until the answers are here if not.

| Body | `together` | `quiet` | |
|---|---|---|---|
| `fib` | yes | yes | blocks of 1, 3 and 4, three layouts, equal to Julia's order |
| `simpson`: loads, and a leaf that may fail | yes | yes | blocks of 2 and 8. With two bad places and the last call first, the machine meets the second one first and falls back; the engine names the first |
| `between`: a division by the first answer stands between the calls | yes | yes | the division waits |
| `endless`: the first call throws, the second alone never ends | yes | yes | with the last call first the frames run on after any number of moves; the budget ends it, and Julia's error comes out |
| `ackermann` | **no** | yes | two frames, one after the other; still right |
| `store_between` | **no** | **no** | run anyway: 14 instead of 7 |
| `store_before` | **no** | **no** | run anyway: 2, 2 instead of 1, 2 |
| `store_twice` | **no** | **no** | run anyway: memory holds 2 instead of 1 |

## Corrections for `RULE.md`

1. **The first paragraph is false as it stands.** "Calls that *different* activations make always go into one new frame together: lanes are separate machines" needs point 2 as well.
   `store_before` has *one* call, and neither the callee nor anything after the call writes: `g(n) = (mem[0] = n; f())` with `f() = mem[0]`. Julia gives 1, 2 for the elements 1 and 2; a frame gives 2, 2.
2. **Point 2 is too weak, and point 4 is why.** It forbids writes in the callees and *between* the calls. A write *before* the first call does harm too: the fallback runs it again.
   `store_twice`: `g() = (mem[0] += 1; f() + f())` with an `f` that throws. Points 1 to 3 hold; Julia leaves 1 in memory, the engine 2.
   Say instead: *no code that the block can reach writes, wherever it stands.* That is what is proved. An engine that keeps writes aside until the block has finished might allow more; that isn't proved here.
3. **Point 1 isn't about being right.** It says which calls can go into the *same* frame. If it fails, the call waits for the next frame, and the answers are still Julia's, as for Ackermann. Only points 2 and 4 are conditions for right answers.
4. **Point 3, sharper.** Putting an operation off is *always* right. Doing one before the answers are here needs three things (`early`): it uses no missing answer; nothing that was put off writes the same register; nothing that was put off still reads it.
   The last two hold by themselves in single-assignment code, but not after registers have been reused. "Can't fail" is needed nowhere: a failure falls back.
5. **Point 4 is confirmed**, and the budget is needed only so that the engine ends: `endless` passes points 1 to 3, and with the last call first its frames never stop (`endless_runs_on`).
6. **On *Order*:** right for an activation that answers. If the first call throws, the forked program may have no finished run, since the second call may never end. Then `Order` says nothing, and only the fallback helps.

## What is left out

- **Writes.** Point 2 is all or nothing here. The exact condition is "no race", which `Owned` can check while it runs; two halves of a sort are therefore refused.
- **The tie to `Order`** is proved for one element that answers. Missing: several elements as tasks of one loop; errors; and that the frame machine's own moves *are* one order of the tasks, move by move. What is proved is that its answers are those of every finished order.
- **One place for each piece.** A new frame starts at one place. After a stop, a piece may hold activations at different places. The theorem covers that, but an engine must split them or mask them.
- **`tree.rt` itself.** The model has its frames, pieces, first-then-second layout, join and fallback, but not its columns, its rounding up to whole vectors, or the arguments that it computes once for each level. No proof here is about its code.
- Loops inside a body, `try`, calls of other functions except by a tag in argument 0, and a stack that runs out in Julia: there, running too deep is an error; here it is only "no answer yet".
- The budget that is enough isn't given as a number, only shown to exist.

## Forecast against result

| File | Forecast | Result |
|---|---|---|
| `Code` | 130 | 148 |
| `Machine` | 130 | 160 |
| `Walk` | 300 | 515 (`PutOff` 211, `Ahead` 304) |
| `Sound` | 200 | 631 (`Fuel` 135, `Sides` 59, `Pieces` 192, `Sound` 245) |
| `Complete` | 250 | 299 |
| `Demo` | 130 | 327 (`Demo` 202, `Refused` 125) |
| `Fork` | 200, or left out | 660 (`Fork` 233, `Paid` 49, `Depth` 378) |
| not foreseen | | `Check` 164, `Layouts` 123, `Theorems` 62 |

- **Sum:** 1,340 forecast, 3,106 written. `Sound` and `Fork` were the worst guesses, three times as long each; in `Sound`, every fact about one activation has to be said again for a piece and for the stack.
- **Likeliest failure, `Complete`:** wrong. The three inductions nest without trouble, because the machine moves are functions and not a relation.
- **`Fork` over the limit:** right about the size, 660 lines instead of 300 at most. I went on because the rest was done and it took well under an hour.
- **General code motion:** affordable, as expected. **Point 2 too weak:** as expected; that point 2 is needed even for *one* call for each activation was not.
