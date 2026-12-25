# X3 lab: admit one reply boundary

This is a deliberately small implementation experiment, 2026-12-25. It proves a structural
reconstruction fact and checks counterexamples at one request/resume boundary. It does **not**
implement, instantiate, or admit a Verne engine. No production source or Rattle source is changed.

The reference state contains an active frame, a caller frame, a pending request and a delivery
count. The other representation is an eight-cell array in a different order, with no stored
frame records. A fixed reconstruction schema gives the logical fields. One accepted reply changes
the active value, clears the pending request, and increments the delivery count; both worlds and
both exception-only roots survive. There is no guest instruction set, dispatch, heap traversal,
handler unwinding or program execution here.

[Integration design](design.md) separates this completed model from the actual `clock` request
boundary, the interfaces needed to connect them, and the remaining gates and effort bands.

## What is proved and what is checked

[Reconstruction.antt](src/Reconstruction.antt) admits 30 declarations, including:

- `ready`: encoding and canonical structural reconstruction agree for every logical state.
- `resume_refines`: the packed update reconstructs to the specified logical update for every
  stored value and answer.
- `roots_preserved` and `worlds_preserved`: those fields survive this update.
- `cannot_consume_twice`: the resulting pending field cannot equal a positive fresh request id.
- `guarded_resume_refines`: structural reconstruction commutes with acceptance **and rejection**
  of a reply token, for every stored value, token and answer.
- `fresh_reply_is_consumed`, `wrong_reply_is_ignored` and
  `replay_after_consumption_is_ignored`: the model's freshness guard consumes a matching positive
  token, ignores a rejected token and cannot deliver again after consumption.
- `reconstruction_cost`: projecting or supplying constants for `n` fields costs `2*n` in the
  declared structural model.

`positive_reference_progress` packages the equality for **one specified transition** with a
one-step witness. It is not a general reachability, termination or fairness theorem. `resume`
is the unguarded internal update; the later `guarded_resume` definitions and theorems formalize
the freshness condition also used by the executable experiment. The TypeScript implementation
is still not proved to refine AnTT. Roots are two direct handles, not a proof of transitive GC roots.

[model.ts](model.ts) is an inspected TypeScript witness checker, not code extracted from AnTT.
Its closed transition language updates bounded scalar cells. Input arrives as bounded JSON,
so reads cannot hide callbacks or reference execution. Decoding admits only field projections
and constants. The deliberately different replay decoder is exercised diagnostically and fails
that admission condition even when its reconstructed answers agree.

The checker computes safety, progress, field preservation and work separately. Weak safety
permits the unchanged reference state; progress additionally requires completing a supported
fresh reply. Candidate evidence never decides acceptance: claimed move counts are compared with
observed matching transitions, and claimed work with the evaluator's own charges. Fixture
expectations are compared only after computing all clauses. Tests deliberately lie about those
expectations to verify they cannot authorize a broken candidate.

## Recorded result

All ten bounded fixtures matched their expected clause failures. Three positive cases admit the
packed representation: a fresh reply, repeated delivery of the same input (the second has no
effect), and a wrong request id (no effect). Seven controls are rejected:

| Control | Distinguishing rejection |
|---|---|
| Store history, run the reference inside decoding | Structural reconstruction and work admission |
| Always refuse | Supported progress |
| Stutter while claiming one move | Supported progress and false evidence |
| Drop the caller's exception-only root | Entry relation and root preservation |
| Restore the wrong world | World preservation |
| Deliver twice despite the right returned value | Reply ownership/accounting |
| Claim zero work for the successful candidate | False evidence |

The formal accept fixture keeps root `7`. The reject fixture attempts to prove `0 = 7` after
dropping it and fails with `TypeMismatch`, as intended. An initial direct fixture invocation
failed with `NoModule`; explicit fixture projects fixed the packaging. That was not counted as
a rejected theorem. The final accepted source has no holes or axioms.

The successful single reply charges 63 model units; repeated input charges 92 within a bound of
99. These are **not timings, allocated bytes, RSS, or a bound on Bun's implementation**. The
ledger charges eight initial cell emissions, 16 field reconstruction units plus three record
assemblies, and per turn eight cell copies, two guard operations, closed update operations and
reconstruction. JSON parsing, checking the witness and printing the report are outside that
execution ledger. All loops in this experiment have fixed schema size or at most two replies.
The structural theorem counts expressions; the executable ledger's additional fixed charges are
inspected code, not yet connected to that theorem by extraction or a compiler proof.

## Reproduce within the bounded budget

Run from the repository root with a sibling `../rattle` checkout containing its existing binaries.
No build or package install is needed. The project files mount that checkout's `std` and `native`.
These commands retain AnTT's trusted warm cache, cap each invocation at 25 seconds and use CPU 2.
Do not raise a limit to turn an inconclusive check into a reported result.

```sh
taskset -c 2 timeout 25s bun docs/research/stackless-horizons/labs/admission/model.ts
taskset -c 2 timeout 25s bun test docs/research/stackless-horizons/labs/admission/model.test.ts
taskset -c 2 timeout 25s ../rattle/rattle/build/cargo/x86_64-unknown-linux-musl/release/antt check -j 1 --process-memory 512MiB docs/research/stackless-horizons/labs/admission/src
taskset -c 2 timeout 25s ../rattle/rattle/build/cargo/x86_64-unknown-linux-musl/release/antt check -j 1 --process-memory 512MiB docs/research/stackless-horizons/labs/admission/fixtures/accept/KeptRoot.antt
taskset -c 2 timeout 25s ../rattle/rattle/build/cargo/x86_64-unknown-linux-musl/release/antt check -j 1 --process-memory 512MiB docs/research/stackless-horizons/labs/admission/fixtures/reject/DroppedRoot.antt
```

The last command **must exit 1**, specifically `TypeMismatch` at
`dropped_root_is_harmless`, with computed expected `Path ℕ 0 7`. A timeout, parse/module error,
hole, or different rejected declaration is not success. The other commands must exit zero.
Warm-cache use is part of this recorded checking boundary; dependencies are trusted from it.

The integrated model and tests also passed the repository's existing TypeScript compiler with
`--strict --noUncheckedIndexedAccess`. If its dependencies are already installed, reproduce without
installing anything:

```sh
taskset -c 2 timeout 25s tools/typescript/node_modules/.bin/tsc --noEmit --strict --noUncheckedIndexedAccess --skipLibCheck --target ES2022 --module ESNext --moduleResolution bundler --allowImportingTsExtensions --typeRoots tools/typescript/node_modules --types bun-types docs/research/stackless-horizons/labs/admission/model.ts docs/research/stackless-horizons/labs/admission/model.test.ts
```

## Source manifest and missing bridge

| Inspected source | Connection to this lab |
|---|---|
| `crutcher/verne@a4f55d521435ec4a9c645ab980f81168913c354d:docs/frontier/rfc02/definition/src/Meaning.antt`, `Engine` | `decode`, `shows`, `seen` and `right` admit history-based decoding. Our algebra is a proposed additional admission restriction, not a replacement proof. |
| Same revision, `definition/src/Driven.antt`, `Ready`, `on_the_run`, `finishes` | Initialization, host transcript and finite-progress claims must connect. Our `ready` is only its small representation analogue; no `Driven` theorem is instantiated. |
| Same revision, `docs/frontier/rfc02/definition/src/{State,Outside,Calls,Step,TenRows}.antt` | The follow-up design traces `clock` from `jl_hrtime` through `waiting`/`answers` and reuses the existing `jl_hrtime_asks`/`jl_hrtime_gives` targets. These sources were inspected, not rechecked by this lab. |
| `crutcher/verne@d6d1c245637159cd26127b87cb037efb784cf159:crates/verne/eval/lemmas/Engines.antt`, `Engine` | Its relation realizes `suc n` reference moves per turn. The lab separates weak state safety from one-boundary progress; always-refusing or stuttering candidates do not satisfy the proposed full admission. |
| This lab's `src/`, `model.ts`, `fixtures/cases.json`, and accept/reject projects | Complete local model and executable evidence. The tests cover false expectations as well as false numerical evidence. |

T's `Input.answers` carries a datum; this lab's positive request id is an **explicit ownership
discipline introduced in the model**, not a claim that the real input protocol already checks ids.
The fresh-id implementation and its direct-root result must be related to the actual task/request
protocol before reuse. The next honest step would pick one concrete request constructor and prove
that connection. This packet stops before that expansion.
