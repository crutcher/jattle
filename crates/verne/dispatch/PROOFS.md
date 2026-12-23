# dispatch: proof ledger

What `dispatch` claims, and how each claim stands (#369; the format is `tools/python/proof_ledger.py`'s).

| Id | Claim | Status | Rests on |
|---|---|---|---|
| `dispatch.code` | `dispatch`, `live`, `applicable` and `beats` are their specs (`specs/Lib.antt`), in a well-formed store of at most `2^32` nodes | proved: `dispatch` | `types.fast-sub`, `types.specific` |
| `dispatch.runs` | the entry `dispatch` runs is applicable, and beats every other applicable entry | proved: `dispatch-runs` | `dispatch.code` |
| `dispatch.none` | when `dispatch` finds no method, no entry is applicable | proved: `dispatch-none` | `dispatch.code` |
| `dispatch.ambiguous` | when `dispatch` reports an ambiguity, the entries it gives are the applicable ones, there is one at least, and none of them beats every other | proved: `dispatch-ambiguous` | `dispatch.code` |
| `dispatch.julia` | `dispatch` picks as Julia 1.14 does | checked: `dispatches_as_julia`, `redefinition_wins_by_world`, and `difftest types` op `dispatch` | `dispatch.code`, `types.specific-julia` |
