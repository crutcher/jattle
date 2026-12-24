# dispatch: method tables, and the entry a call runs

Julia 1.14's dispatch over Stage A types (#640, M7; the survey and design are
`docs/design/dispatch.md`). A method table is a list of entries, each a signature's handle in
[`types`](../types)' store and the worlds it is live in. `dispatch` gives what a call of a given
type, in a given world, runs:
- **`Runs(k)`:** the applicable entry that beats every other applicable one;
- **`NoMethod`:** no entry applies;
- **`Ambiguous(app)`:** some apply, but none beats all the others.

Specificity isn't transitive, so the claims don't assume an order: they say exactly what each answer
means (`lemmas/Dispatch.antt`).

- **Done:** the spec, the code proved equal to it, and the three claims (#640, layer 3a); the
  difftest against Julia's method tables (layer 3b).
- **Next:** calls through dispatch in `eval` (#641), and `MethodError`'s messages (#642).

**Use it when** a call has to pick a method from a table of signatures.
**Not for** a method's own code, or running it: `eval` does that (#641).

## What it offers

| Item | What it gives |
|---|---|
| `Entry` | A table's entry: `sig`, the signature's handle (a tuple type); `method`, an index the caller keeps; `min` and `max`, the first and last world it is live in (`None`: every later one). |
| `Dispatched` | `Runs(k)`, an index into the table; `NoMethod`; `Ambiguous(app)`, the applicable entries' indices, in order. |
| `dispatch(store, decls, table, w, ct)` | What a call of type `ct` in world `w` runs (`specs.dispatch`), as above. Requires a well-formed store (`types::well_formed`) of at most 2^32 nodes. |
| `live(w, e)`, `applicable(store, decls, w, ct, e, bd)` | Live in world `w`; and the call's type under the signature too (`specs.live`, `specs.applicable`). `bd` is the store's `types::subtype::bound` (required: `bd ≡ sa.bound store`), which `dispatch` computes once per call, since it reads every node. |
| `beats(store, decls, e, f, bd)` | Julia's `jl_method_morespecific` (`specs.beats`): `e`'s signature more specific (`types::specific::more_specific`), or, between type-equal signatures, `e` defined in a later world. |

## Specs

| File | What it defines |
|---|---|
| [`Lib.antt`](specs/Lib.antt) | `live`, `applicable`, `beats`; by index, `applicable_at`, `beats_at`; `applicables` (the applicable entries' indices), `wins` (beats every other of a list), `first_winner`, `decide`, `dispatch`. |
| [`Lemmas/Dispatch`](lemmas/Dispatch.antt) | The claims: `dispatch-runs` (the entry run is applicable, and beats every other applicable entry), `dispatch-none` (none applicable), `dispatch-ambiguous` (the entries given are the applicable ones, at least one, none beating every other). With `app-below`, `app-at` (an index is among `applicables` exactly when its entry is applicable), `fw-some`, `fw-none`, `wins-at`, `decide-runs`, `decide-none`, `decide-amb`. |

## How it is checked

- **Proofs:** each function is proved equal to its spec, and the three claims are proved of the
  spec. The crate is `#![total]`. `<:` is `types::fast::is_subtype_fast_bd`, which is `is_sub` in a
  well-formed store (`fast-is_sub`), given the store's bound.
- **Planted bugs,** each refused by the build: a type-equal tie going to the earlier entry; an
  entry not live in its first world; the first applicable entry taken as the winner; a false
  `dispatch-none`.
- **Tests** (`src/tests.rt`): `dispatches_as_julia`, with `p(xs::Integer...)`, `p(x)` and
  `p(x, ys::Int...)`. `p(1)` is ambiguous, though `p(x)` applies too and lies between the other two
  in specificity. The test also checks `p(1.0)`, `p()`, `p(1.0, 2)`, `p(1, 2)` and
  `p(nothing, nothing)`, and that nothing is live before the methods' world.
  `redefinition_wins_by_world`: the newer of two type-equal entries wins, and the older still runs
  in the world before. Each case is as Julia 1.14.0-rc1 answers it.
- **Against Julia** (layer 3b): `tools/python/difftest.py types`, op `dispatch`, through `types`' driver.
  - **Each case:** a table of 1 to 4 signatures and a call.
  - **The oracle** defines each signature, in order, as a method of a fresh function. It finds the
    call's method with `which`, and tells ambiguity from no method as `showerror` does.
  - **The generator** makes later signatures mutations, repeats (redefinitions) or reversals of
    earlier ones, and numeric-tower pairs `(x, y)`, `(y, x)`. It reads calls off a signature most
    often.
  - **The spread:** of 3,000 cases, about 1,000 run a method, 350 are ambiguous, and 1,600 find
    none. 5,000 cases agree.
  - **Plants it catches,** in spec and code together: the older of two type-equal entries winning
    (329 of 3,000 differ), and an ambiguity running the first applicable entry (386).
  - **Not covered:** calls with type values (`f(Int)`). In 1.14 `Type{Int} <: DataType` is false,
    yet such a call reaches `f(::DataType)`: that is for the calls layer (#641). Older worlds are
    covered only by the tests.

## Pitfalls

- **`Ambiguous` gives every applicable entry, not Julia's candidate list.** Julia's message lists
  only the entries that aren't dominated: `p(1)` lists `a` and `c`, not `b`. `MethodError`'s
  messages (#642) choose them.
