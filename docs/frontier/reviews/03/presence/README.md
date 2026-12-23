# presence: a store whose model says which objects it still holds

A spike for the review of RFC 03 (`docs/frontier/rfcs/03-heap-and-state-interfaces.md`, spike 2b). It is
`ghost_heap`'s store with presence added to its model: `specs.Heap` is every object ever allocated
(`objects`, read from a `Vec<Seen<u64>>`) and the slots still held (`held`). So `load` is total. It
requires its object present and promises that object's value. Nothing uses it.

**Use it when** you want to see what a client of a collected store proves. **Not for** real use. It has
no collector over roots: `drop_object` frees one object, as a collector would, and its objects hold no
references.

| Item | Contract in words |
|---|---|
| `Store::alloc(v)` | `v` joins the objects and is held; the result is its handle |
| `Store::drop_object(h)` | the objects are unchanged; every other slot is unchanged; `h` is no longer present |
| `Store::load(h)` | requires `h` present; the result is object `h` |
| `two_and_load()` | two allocations, then a load of the first: 1 |
| `load_after_collect()` | the same, with the second object dropped before the load: 1 |

## How it is checked

`bazel build //docs/frontier/reviews/03/presence` proves every contract and both invariants. The
tactic proves the two clients, `alloc`'s contracts and `load`'s result without help. The proofs by hand
are spike 2's two invariants, `load`'s bound and `drop_object`'s two new clauses. Four planted bugs
were refused: a client loading the object it dropped (refused at `load`'s `requires`), a client dropping
the object it then loads, `load` returning 0, and `drop_object` not emptying the slot. There are no tests.

## Pitfalls

- A `requires` on a `&self` method speaks of `self.now`, which the answer reaches as
  `known.args.self.now`, not as `known.fields_of-self`.
