# dispatch: proof ledger

What `dispatch` claims, and how each claim stands (#369; the format is `tools/typescript/src/proof_ledger.ts`'s).

| Id | Claim | Status | Rests on |
|---|---|---|---|
| `dispatch.code` | `dispatch`, `live`, `applicable` and `beats`, and the cache's `new_cache`, `probe`, `remember` and `dispatch_cached`, are their specs (`specs/Lib.antt`), in a well-formed store of at most `2^32` nodes | proved: `dispatch` | `types.fast-sub`, `types.specific` |
| `dispatch.runs` | the entry `dispatch` runs is applicable, and beats every other applicable entry | proved: `dispatch-runs` | `dispatch.code` |
| `dispatch.none` | when `dispatch` finds no method, no entry is applicable | proved: `dispatch-none` | `dispatch.code` |
| `dispatch.ambiguous` | when `dispatch` reports an ambiguity, the entries it gives are the applicable ones, there is one at least, and none of them beats every other | proved: `dispatch-ambiguous` | `dispatch.code` |
| `dispatch.cache` | a call through the leaf cache (`dispatch_cached`, `specs.through`) gets `dispatch`'s answer after the store's check, while the cache holds for the store, declarations and table (`specs.CacheOk`); and the cache holds after (`keeps-through`); an empty cache holds for anything (`empty-ok`) | proved: `through-ok` | `dispatch.code` |
| `dispatch.world-frame` | entries whose first world is after `w`, appended to the table, change no dispatch in `w` (#2111; Juliette's context irrelevance, *World Age in Julia* Lemma 4.4): a claim about a call in world `w` survives later definitions | proved: `world-frame-all` | `dispatch.code` |
| `dispatch.julia` | `dispatch` picks as Julia 1.14 does | checked: `dispatches_as_julia`, `redefinition_wins_by_world`, and `difftest types` op `dispatch` | `dispatch.code`, `types.specific-julia` |
| `dispatch.marks` | every function ends and never panics, but those that state an exemption with its reason (`#[partial]` for a printer or a test, `panics_only_if` for an abort by design); a caller's proof uses both | proved: `marks` | |
