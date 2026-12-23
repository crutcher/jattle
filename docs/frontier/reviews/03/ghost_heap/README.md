# ghost_heap: a store whose model is every object it ever held

A spike for the review of RFC 03 (`docs/frontier/rfcs/03-heap-and-state-interfaces.md`, spike 2). A
`Store` of `u64` objects keeps `history: Vec<Seen<u64>>`, a zero-sized snapshot of each object at
allocation, beside `slots: Vec<Option<u64>>`, the objects it still holds. Its model is the history, so
emptying a slot, as a collector does, leaves the model equal. Nothing uses it.

**Use it when** you want to see a data witness that a Rattle `Model` projects, where a `ghost` field
(a claim, not data) can't serve. **Not for** real use: no collector, no roots, and `load`'s contract is
partial, because presence isn't in the model (the RFC's spike 2b).

| Item | Contract in words |
|---|---|
| `Store::alloc(v)` | the model gains `v` at the end, and the result is its handle |
| `Store::drop_object(h)` | empties slot `h`; the model is unchanged |
| `Store::load(h)` | if it returns `Some(v)`, the model has `v` at `h` |

## How it is checked

`bazel build //docs/frontier/reviews/03/ghost_heap` proves every contract and the two invariants
(`same_length`, `agrees`). Three planted bugs were refused: `drop_object` also snapshotting, `alloc`
snapshotting 0, and `load` returning `Some(7)`. There are no tests. The `rss` package beside it is
unproved.

## Pitfalls

None recorded yet.
