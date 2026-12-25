# RFC 02, the open half: everything in one place

Research for #921, #1637 and #1638: handlers (`try`, `catch`) and a collector's roots, for Verne's two evaluators.
**Not for building on:** the code in `crates/` on this branch is spikes. It starts from `b33144ae`, the streaming stack.

| What | Where | State |
|---|---|---|
| Handlers, the design | [../../rfcs/02-handlers.md](../../rfcs/02-handlers.md), model in [../02-handlers](../02-handlers/README.md) | The model is proved. Its sizes are out of date: see B2 |
| Roots, nested runs, reads, the design | [../../rfcs/02-roots.md](../../rfcs/02-roots.md), model in [../02-roots](../02-roots/README.md) | The model is proved. Where it collects is out of date: see A2 |
| Briefs for A1, A2 and B1 | [../../rfcs/02-spikes.md](../../rfcs/02-spikes.md) | A1 hasn't run |
| B1, handlers in the real evaluators | [b1](b1/README.md) | Works, unproved |
| B4, what `e` is | [b4](b4/README.md) | A value, made once, at the catch |
| B2, the proofs of handlers | [b2](b2/README.md) | `eval`, `ir`, `types` and `base` proved, on `spike/rfc02-b2`; `lower` and `cli` not |
| A2, a rough collector | [a2](a2/README.md) | Works, unproved; its timings wait for a quiet machine |

**This branch has B2 and A2 together** (2026-12-25). Two lines clashed. The merged code builds unproved, and:

- all 68 handler cases are right on the recursion, on the machine and on the machine paused after each move;
- the collector's root programs are right in 45 runs;
- all 211 conformance programs print the same on the machine with a collection before every move, and 422 runs without one are
  the same as before the collector.

**Not proved together:** B2's proofs read a cell by its position in a `Vec`, and here the heap is a store. That is spike A3.
