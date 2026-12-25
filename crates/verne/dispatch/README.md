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

A leaf cache of its answers (#352), keyed by the call's type and world, gives a call exactly what
`dispatch` gives, for as long as the store, the declarations and the table it holds for stay the same
(`lemmas/Cache.antt`).

The world frame (#2111): an entry born after world `w`, appended as `define` appends it, changes no
dispatch in `w` (`lemmas/Frame.antt`). So a claim about a call in world `w` survives later definitions.

- **Done:** the spec, the code proved equal to it, and the three claims (#640, layer 3a); the
  difftest against Julia's method tables (layer 3b).
- **Done:** the leaf cache, its spec as a `PSt`, and the claim that a call through it gets the search's
  answer (#352, layer 1); [`dispatch_bench`](bench) times both.
- **Done:** `eval` calls through the cache, kept in its `Defs` (#352, layer 3).
- **Next:** keep answers across a grown store (the store frame) and over a world range, and a key that
  skips interning the call's type (see the follow-ups on #352).

**Use it when** a call has to pick a method from a table of signatures.
**Not for** a method's own code, or running it: `eval` does that (#641).

## What it offers

| Item | What it gives |
|---|---|
| `Entry` | A table's entry: `sig`, the signature's handle (a tuple type); `method`, an index the caller keeps; `min` and `max`, the first and last world it is live in (`None`: every later one). |
| `Dispatched` | `Runs(k)`, an index into the table; `NoMethod`; `Ambiguous(app)`, the applicable entries' indices, in order. |
| `dispatch(store, decls, table, w, ct)` | What a call of type `ct` in world `w` runs (`specs.dispatch`), as above. Requires a well-formed store (`types::well_formed`) of at most 2^32 nodes. |
| `live(w, e)`, `applicable(store, decls, w, ct, e, bd)` | Live in world `w`; and the call's type under the signature too (`specs.live`, `specs.applicable`). `bd` is the store's `types::subtype::bound` (required: `bd ≡ sa.bound store`), which `dispatch` computes once per call, since it reads every node. |
| `Cache`, `new_cache()`, `SLOTS` | A leaf cache (#352): `SLOTS` (64) slots, each an `Option<Hit>`; a call's type picks its slot (`ct % SLOTS`). `new_cache` is empty (`specs.empty_cache`), and holds for any store, declarations and table (`empty-ok`). |
| `Hit` | A cached answer: `ct`, the call's type; `world`; `entry`, the index of the entry it runs. |
| `dispatch_cached(store, decls, table, w, ct, &mut cache)` | What a call runs, through the cache (`specs.through`): its hit, or else `dispatch`'s answer, which it then holds if it runs a method; `None` if the store isn't well formed. While the cache holds (`specs.CacheOk`), that is `dispatch`'s answer after the store's check (`through-search`), and the cache still holds after (`keeps-through`). Requires a store of at most 2^32 nodes. |
| `probe(&cache, w, ct)`, `remember(&mut cache, w, ct, k)` | Its two steps: what the cache holds for a call (`specs.probe`); the cache holding that the call runs `k` (`specs.remember`). |
| `beats(store, decls, e, f, bd)` | Julia's `jl_method_morespecific` (`specs.beats`): `e`'s signature more specific (`types::specific::more_specific`), or, between type-equal signatures, `e` defined in a later world. |

## Specs

| File | What it defines |
|---|---|
| [`Lib.antt`](specs/Lib.antt) | `live`, `applicable`, `beats`; by index, `applicable_at`, `beats_at`; `applicables` (the applicable entries' indices), `wins` (beats every other of a list), `first_winner`, `decide`, `dispatch`. |
| [`Lib.antt`](specs/Lib.antt), the cache | `hit`, `slot_of`, `empty_cache`, `answer`, `probe`, `remember`, `learn`; `through`, a call through the cache as a `PSt Cache (Option Dispatched)` (facts' `PlainState`); `CacheOk`, the cache holding for a store, declarations and table (opaque: its laws are below). |
| [`Lemmas/Cache`](lemmas/Cache.antt) | The cache's claims: `through-search` (a call through a cache that holds gets `dispatch`'s answer), `keeps-through` (the cache holds after, in facts' `Keeps` form), `through-ok` (both); `empty-ok`, `probe-hit` (a hit is the search's answer, in a well-formed store), `remember-ok`, `learn-ok`. |
| [`Lemmas/Dispatch`](lemmas/Dispatch.antt) | The claims: `dispatch-runs` (the entry run is applicable, and beats every other applicable entry), `dispatch-none` (none applicable), `dispatch-ambiguous` (the entries given are the applicable ones, at least one, none beating every other). With `app-below`, `app-at` (an index is among `applicables` exactly when its entry is applicable), `fw-some`, `fw-none`, `wins-at`, `decide-runs`, `decide-none`, `decide-amb`. |
| [`Lemmas/Frame`](lemmas/Frame.antt) | The world frame (#2111, Juliette's Lemma 4.4): `world-frame` (an entry whose first world is after `w`, appended, changes no dispatch in `w`), `world-frame-all` (any number of them). With `late-not-applicable`, `apps-snoc`, `apps-below`, `beats-snoc`, `wins-snoc`, `fw-snoc`, `decide-snoc`, `get-snoc`. |

## How it is checked

- **Proofs:** each function is proved equal to its spec, and the three claims are proved of the
  spec. The crate is `#![total]`. `<:` is `types::fast::is_subtype_fast_bd`, which is `is_sub` in a
  well-formed store (`fast-is_sub`), given the store's bound.
- **The cache's planted bugs,** each refused by the build: a hit that ignores the world
  (`probe-hit`'s proof fails); an ambiguity held as a hit (`learn-ok`'s).
- **Planted bugs,** each refused by the build: a type-equal tie going to the earlier entry; an
  entry not live in its first world; the first applicable entry taken as the winner; a false
  `dispatch-none`.
- **Tests** (`src/tests.rt`): `dispatches_as_julia`, with `p(xs::Integer...)`, `p(x)` and
  `p(x, ys::Int...)`. `p(1)` is ambiguous, though `p(x)` applies too and lies between the other two
  in specificity. The test also checks `p(1.0)`, `p()`, `p(1.0, 2)`, `p(1, 2)` and
  `p(nothing, nothing)`, and that nothing is live before the methods' world.
  `redefinition_wins_by_world`: the newer of two type-equal entries wins, and the older still runs
  in the world before. Each case is as Julia 1.14.0-rc1 answers it.
- **Mutants:** `tools/python/mutants.py dispatch --all` (#1484): 50 of 50 killed. Each function is
  proved equal to its spec, so a mutant that changes what it returns fails its proof; the rest fail
  the tests. `tests/mutants/dispatch.txt` is empty of survivors and puts the crate in presubmit's
  sample.
- **Against Julia** (layer 3b): `tools/typescript/src/difftest.ts types`, op `dispatch`, through `types`' driver.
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

- **A cache holds for one store, one list of declarations and one table.** Its owner keeps that
  (`CacheOk`), and empties it (`new_cache`) when any of them changes: a grown store can change
  `is_sub`'s answers on old handles in the model, since the store's length sets its fuel, so no
  answer is known to survive a change yet (the store frame, RFC 11's `SameBelow`). The key's world
  is exact: an answer found in world 3 isn't used in world 4.

- **`Ambiguous` gives every applicable entry, not Julia's candidate list.** Julia's message lists
  only the entries that aren't dominated: `p(1)` lists `a` and `c`, not `b`. `MethodError`'s
  messages (#642) choose them.
