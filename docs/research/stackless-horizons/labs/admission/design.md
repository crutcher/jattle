# X3 structure and real-engine integration

Design snapshot, 2026-12-25. The lab now has a complete **small boundary model**: unlike storage,
structural reconstruction, a guarded reply update, a universal local correspondence, and
executable negative controls. It is not a partially verified production engine. The missing work
is the connection to real task states, primitive execution, observations and the executable host.

## What is built

| Layer | Present evidence | Boundary |
|---|---|---|
| Logical/packed representation | `ready`, `resume_refines`, worlds and direct-root lemmas | Two fixed frames and eight scalars, with no heap graph or variable frame chain |
| Structural decoder | Projection/constant syntax and `reconstruction_cost` for arbitrary expression lists | Abstract field cost; no actual allocation or latency theorem |
| Fresh reply protocol | `guarded_resume_refines`, fresh consumption, rejected-token identity, replay-after-consumption identity | One waiting boundary; no theorem that a newly issued token is never reused across future requests |
| Executable admission witnesses | Ten bounded fixtures and three tests, including false evidence and expected-result mutations | Inspected TypeScript, not extracted code; finite cases do not prove all candidates correct |
| Actual Julia integration | Exact source boundary identified below | No T `Engine`, E `Engine`, real request adapter, or Rattle implementation instantiated |

The small increment in this pass adds seven definitions/theorems for the guard. AnTT accepted
30 declarations with no holes or axioms, using trusted warm dependencies, one CPU and a
25-second invocation limit. Existing executable behavior did not change. A matching token now
has a symbolic model theorem as well as bounded executable evidence.

## The first real constructor: `clock`

Use the pinned research definition T,
`crutcher/verne@a4f55d521435ec4a9c645ab980f81168913c354d`, as the first integration target.
Do not describe this as a new read protocol on shipped main.

1. `definition/src/State.antt` defines `Request.clock`, `Datum.number n`, `Doing.waiting q`,
   and `Input.answers d`. **There is no numeric request id in `Input.answers`.**
2. `Outside.outside N.jl_hrtime J w none t []` asks for `clock` through `asking`.
   With `some (clock, number n)`, it returns `says (bits t n)` without changing the state.
   `TenRows.antt` already states and proves `jl_hrtime_asks` and `jl_hrtime_gives`; reuse them.
3. `Step.does J th T (waiting q) (answers d)` calls `does_statement` with
   `some (q, d)` and the existing task stack. The statement is evaluated again. `Outside.asking`
   checks that the repeated request matches `q`; `Calls.foreign` turns its result into
   `gives` or `asks`, and `Step.after` stores the next task action.
4. `Driven.Host` supplies answers from the transcript and request. `Ready` connects initial
   engine and reference states. Its one-thread results are the eventual composition target.

`clock` is suitable because its primitive-row theorem already covers a numeric reply and
unchanged state. It avoids introducing byte-buffer allocation, partial writes or aliasing into
the first bridge. A text reply is outside its numeric host contract and reaches `can't_happen`;
the adapter must reject that payload, not quietly coerce it.

The next proof must still lift this row fact through `does_statement`, the real call destination,
`after`, and the selected task update. The lab's assignment to `active.value` is not that proof.
In particular, return/store failure, stack context and world restoration cannot be inferred from
the primitive returning a number.

## Integration interfaces

These are proposed interfaces to specify, not names already exported by Verne.

| Interface | Required meaning | First restricted implementation |
|---|---|---|
| `Supported(s)` | The exact real states and host inputs covered; preserved until a declared exit | One thread, one `jl_hrtime` statement, numeric replies, fixed supported call destination |
| `Init(image, s)` | Produces an executable state related to the pinned reference state | Preserve code/world/object identities; rearrange live frame fields only |
| `Related(e, s)` | Agrees on supported values, worlds, task action, caller context and future-visible roots | Structural reconstruction into the real selected task; identity relation for unchanged process/heap |
| `Issue(e)` | Exposes the real pending request and an adapter-owned token | `clock` plus `(task identity, generation)`; repeated polling of one wait reuses its outstanding token |
| `Accept(token, datum, e)` | Consumes only the current outstanding request exactly once | Check task, generation and numeric payload before translating to T's `answers (number n)` |
| `Turn(e, input)` | Performs a bounded region and yields a related state or a declared exit | One accepted reply through the real statement path, without interpretation inside reconstruction |
| `Materialize(e)` | Reconstructs supported logical state using permitted operations | Checked slot projection and bounded copies; no guest replay or opaque callback |
| `Charge(e, region)` | Bounds modeled implementation operations independently of a claimed certificate | Counts derived from closed operations and validated sizes; keep wall time and physical memory separate |

The token is adapter state erased by `Related`; it is not a new Julia value or an invented
field of T's protocol. A stale token rejected by the adapter must not become a Julia exception
without a separate semantic decision. Invalid submissions are not counted as successful engine
turns to fake positive progress.

Generation freshness is an open obligation. Two successive `clock` requests have identical
request values, so request equality alone cannot reject an old answer during a later wait.
The next ownership test must contain two requests, repeated polling, a stale reply from the
first request during the second, and transfer to the wrong task. Counter exhaustion needs an
explicit bounded-host policy; arbitrary-precision model naturals do not settle it.

## Separate proof obligations

**Meaning and support.** State initialization and one-turn correspondence over every admitted
entry state and permitted reply, not just successful return cases. The observation profile must
include returned aliases, errors and later interactions when those become supported. A refusal
on an advertised input fails support even if partial-correctness safety remains true.

**Progress.** T's `Meaning.Engine.right` relates one supplied input followed by quiet moves;
`Driven` proves facts under its one-thread host assumptions. E's relation-based `Engine` at
`crutcher/verne@d6d1c245637159cd26127b87cb037efb784cf159:crates/verne/eval/lemmas/Engines.antt`
instead requires a positive `suc n` reference walk per turn. They are distinct contracts. E's
current evaluator is not the T request machine, so the clock adapter cannot simply be mounted
into E. Choose one bridge, or prove a connection between the two definitions explicitly.

For the first T bridge, prove completion of the supported reply boundary and that rejected
adapter inputs neither consume a request nor create a guest step. General administrative
stuttering later needs a decreasing rank. This lab's `positive_reference_progress` is only
a one-transition equality; a guessed numeric count cannot substitute for that relation.

**Reconstruction and roots.** Relate the real stack shape, code/PC, return destination, worlds,
pending operation and relevant exception state. Derive the collector projection from the same
map, but prove traversal completeness separately. Finalizers, weak references, pointer-derived
integers and relocation remain excluded until their observation laws are specified. An identity
heap relation makes the first gate smaller without pretending relocation is solved.

**Work and space.** Structural syntax rules out the lab's replay decoder. It does not prove that
the concrete implementation of a read, copy, arithmetic operation or allocator is cheap. Link
charges to actual Rattle operations and size bounds before claiming executable adequacy. Then
account for allocated capacity, object payloads, temporaries, pending requests and host buffers.
Keep exact cutoff profiles separate from sufficient-resource completion. No current result is
a universal latency, native-stack or RSS bound.

## Next gates and how far a full result is

Effort bands below are planning estimates for a focused contributor with the existing toolchain;
they are not measurements or promises. A session means a bounded half-day research block.

| Gate | Concrete result | Indicative effort | Stop or narrow when |
|---|---|---|---|
| G1: real request/adapter relation | Specify the clock adapter, reuse both `TenRows` lemmas, check two-request token ownership | 1–3 sessions | Issuing/consuming the token needs a hidden host-side execution step or changes guest behavior |
| G2: unlike real task state | Prove initialization, reconstruction and guarded resumption through one actual `Step` path | 3–6 sessions after G1 | Each path needs an unrelated full interpreter proof; record the first missing lemma |
| G3: executable small engine | Rattle implementation of that slice with the same contract, explicit fallback and negative controls | 4–10 sessions after G2 | The proof stops before slot access, conversion, fallback or the host boundary |
| G4: useful region | Add one ordinary call and one exceptional exit; measure whether the shared map/checker amortizes | Several weeks, uncertain | Logical frames, live roots or failures cannot be recovered without whole-history replay |
| General engine admission | Variable stacks, broad primitives, heap representation, concurrency and supported host effects | Open-ended research programme | Do not infer this milestone from a declaration or fixture count |

The bold destination remains independently checked engines sharing meaning, reconstruction and
resource interfaces. This lab has made the interface distinctions executable and supplied one
universal local theorem. It has not crossed G1. The most informative next work is the small real
clock bridge, not increasing the synthetic instruction set or the number of model fixtures.
