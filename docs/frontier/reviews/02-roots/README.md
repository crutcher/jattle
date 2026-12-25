# roots: two evaluators over a heap that is collected

The model for [02-roots.md](../../rfcs/02-roots.md) (#1638): a recursion and a machine that share one
step, as Verne's do, over a heap from which a collector takes cells. It is specs and proofs only.
Nothing uses it.

**Use it when** you write M8's roots, or its contracts on the evaluators. **Not for** the collector's
own algorithm, or for how it marks: here a collector is anything that keeps its promise (`Collects`).

| Item | What it says |
|---|---|
| `Model.step` | one instruction: new, load, store, globals, call, return. A cell that is gone ends the run as `lost` |
| `Model.rec`, `Model.move` | the two evaluators: a caller on the host's stack, or in `callers` |
| `Model.roots` | the running frame, the globals, and every caller's frame |
| `Model.Collects` | what a collection promises: what is reached is held; what a held cell holds is held; only cells that were made are gone |
| `Collect.step-sound` | with its frame, the globals and the held cells' fields held, a step is the step of a heap never collected, and leaves them held |
| `Collect.gc-same` | **a collection between any two moves leaves the machine's run alone**, move for move |
| `Collect.rec-same` | the recursion over a heap collected before the run is the recursion over one never collected; nothing is asked of its callers |
| `Collect.reach-held`, `exact-collects` | what is held covers what is reached (RFC 03's validity); a collector that takes exactly what isn't reached keeps the promise |
| `Agree.sim` | a run of the recursion that ends is the machine's run, above any callers; no roots in it |
| `Agree.agree-gc` | **so the two agree, whatever the machine collects, and whenever** |
| `Planted.bug-refused` | `gc-same` with the callers' frames left out of the roots is false |

## How it is checked

`bazel build //docs/frontier/reviews/02-roots:roots` proves all of it; there are no axioms and no holes.
Four plants were refused on 2026-12-25:

- `Planted.antt` keeps one: a caller holds the only handle of a cell while its callee runs. A collector
  that is right in all but its roots takes the cell, and the run ends `lost` where it should give 7.
- With the callers' frames, the globals, or the running frame taken out of `roots` itself, `collected`
  doesn't check. The first of these was also run under Bazel.

## What it leaves out

- **Verne's own step.** `step-sound` is for seven instructions. For `s_step` it is still to prove, and it
  is most of the work (layer 2 of the page).
- **Jumps, handlers and the depth limit.** `gc-same` is move for move, so a limit counted in moves or
  callers is met at the same place. `sim` has no depth limit, and one unit of fuel is not one move, so it
  speaks only of runs that end.
- **The code.** Presence as a precondition of `load` was shown for a store in RFC 03's spike 2b
  (`rfc/03`, `docs/frontier/reviews/03/presence`).

## Pitfalls

- **A plant on `roots` alone proves little.** `collected` would also refuse a harmless change of shape.
  `bug-refused` is the one that shows a wrong run.
- **`Allowed` must have the case where nothing is collected** (`g ≡ g0`). Without it each move asks for a new
  collection, and then the planted bug's run isn't allowed: the next collection would have to bring the
  cell back.
