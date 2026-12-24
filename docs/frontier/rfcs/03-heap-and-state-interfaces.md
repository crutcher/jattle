# RFC 03: A heap that never collects in the spec, behind state interfaces

> **Verdict: revise.** 2026-12-23, evening: a research phase with no builds, on branch `rfc/03` (from
> `rfc/base` at `730fdc7`). Code was read at `main` `1bde1a2`. Line numbers in what this phase added
> point there, and older text keeps the commit it names. RFC 02 is cited at `rfc/02` `33601eb`.
> - **Interface style: lenses and zooms, every setter written with record update syntax, and an
>   interface's laws as lemmas beside definitions that compute** (Interfaces). Of the three styles
>   compared there, this is (b), lenses and zooms, spelled with (c), setters written with update syntax.
>   It is not (a), the draft's form: a record of heap operations with law fields that specs compute
>   through.
>   - `main` already reaches state this way, and it proves: 6 lenses and 10 zooms, with reval's locals
>     through facts' `Indexed`.
>   - The case against (a) rests on the heap. It has one instance, and its spec representation doesn't
>     change (next bullet), so law fields would buy nothing that lemmas beside the list functions don't.
>     As an `instance` it would be abstract by design. #911 would touch it only through combinators that
>     are generic over the record.
>   - #910's failing definition went through `list-semigroup`, an `instance` not marked `abbrev`
>     (`Zoo.antt:141`), which AnTT keeps abstract by design. So part of #910 may be a one-word change in
>     Verne *(inferred, untested)*.
>   - An update of a variable elaborates to the hand-written literal, up to unfolding a projection
>     function, so update syntax gives #910 and #911 nothing to fail on. `syntax/specs/Parse.antt`
>     already has 42 record updates.
>   - ADR 0003's library route is facts itself, plus a `heap` crate for the code's store.
>   - No Rattle change is needed. Two narrowed asks, which extend #910 and #911, would make (a) provable
>     as an instance.
> - **The heap changes representation only below the model,** so the spec needs no barrier for the
>   collector. Decision 1 keeps `Process.heap : List Cell`. Collection, presence and the slot map live in
>   the code's store, behind its Rattle contracts. Those contracts are the heap's interface. M8's
>   `Memory` is another matter: a new kind of object, which changes the heap's element type in the spec.
>   A barrier would have had to change with it (The heap).
> - **Every item re-forecast at `1bde1a2`** (Follow-up work).
>   - **Setter rule:** 36 literals of the six state records in the specs and proofs (9 of them `Process`,
>     up from 6 at `7f00e9a`), 4 of them in proof files, and none written with update syntax. Forecast:
>     at most 5 proof lines change: `state0` moves, and one proof rebuilds a `Machine` from its fields.
>     The tree evaluator's `State` is left out, since ADR 0008 (proposed on `rfc/04`, where it was drafted as 0004) freezes it at M4.
>   - **Interning:** keep it. When RFC 04 adds user calls to reval, route them through `apply`'s dispatch.
>     The decision is due before RFC 04's item 8, which waits for RFC 02's machine and #795's split.
>   - **Collector:** designed over (b), and called between top-level statements. It moves to `s_run`'s
>     loop head once RFC 02 makes the callers data.
>   - **What waits for RFC 02:** collection inside calls, the roots as a function of its `State`, and
>     `s_apply`, its copy of `apply`.
>
> **Earlier verdict: revise.** 2026-12-23, Opus review of `7f00e9a`, rechecked against `main` at `941d256`
> (branch `review/rfc-03`; spikes 1, 2b and 3 run, spike 2 in part).
> - **Keep decision 1** (the spec heap only grows; collection never changes the model), but replace its
>   mechanism. A Rattle `ghost` field is a claim about the real fields, not data, so it can't hold the
>   history. A `Vec<Seen<Obj>>` field can, and costs no memory (10⁸ entries, 1.9 MB peak). The RFC left out
>   **presence**: the store's model must also say which objects it still holds. With that (spike 2b),
>   `load` is total, and the tactic proves unaided that a client of two `alloc`s and a `load` gets its
>   value, also after the other object is collected. Loading the collected one is refused.
> - **`main` has since taken part of the proposal.** #740's mutable-struct layers (#818, #820–#822) put a
>   heap in `Process`: a `List Cell`, cells only ever appended, `===` by cell. That takes decision 2 for
>   struct instances and the spec half of decision 1. Nothing collects yet and there is no `objectid`.
>   Adding the field changed no proof (#818), as spike 1 measured.
> - **Problem 1 is overstated.** `Agree` relates two *spec* states, and only the implementation will
>   collect, so collection can't reach `Refine.antt`. The cost falls on the implementation's contracts
>   that read cells (six functions in `reflect.rt` on `main`). Amend SPEC.md's claim 3 to pin equality.
> - **Replace decision 3's mechanism (measured).** A field with no meaning costs 13+/8− and no proof edit
>   today. Behind `unfoldable` laws it costs 21+/12− and one more law, after a 55+/8− fix-up. With record
>   update syntax in the setters it costs 8+/3−. Adopt that rule, and keep `unfoldable` for a component
>   whose representation is about to change.
> - **Decision 4 is cheap now, and still open on `main`.** Spike 3: dropping the interned call tuple from
>   `apply`'s result breaks only `apply`'s own proof. #352 interns, so it needs no `agrees`.
> - **Missing pieces, and a split decide-by.** Julia reuses the `objectid`s of dead objects, so an
>   injective `ids` is stricter than Julia. Also missing: a worklist marker over RFC 02's frames, and
>   `Core.Box` decided in scope resolution. Decide the setter rule now; collection (claim 3, presence,
>   validity) when #27's collector is designed; decision 4 before `reval` covers user calls.

*Scratch draft, 2026-12-23, against `main` at `7f00e9a`. Not a decision. Paths without a prefix are under
`crates/verne/`; line numbers are at `7f00e9a`. Research behind it, in `docs/frontier/research/`: heap
(all), proofeng (R2, R4, P1), perf (R1, R3, P2), programs (R4–R5). Revised by the review above. The spikes
are `spike:` commits on `review/rfc-03`, with their code under `docs/frontier/reviews/03/`.*

## Context

Verne is Julia 1.14's core, written in Rattle (a verified language) with specs and proofs in AnTT. Each
`eval_ir` function that takes the machine says its new `Machine` is *equal* to a spec function's
(`m.new ≡ spec…`). That is 21 of `eval_ir.rt`'s 68 `ensures`. All evaluator state that outlives a
statement lives in one record, `Process` (`eval/specs/Process.antt:71-77`): globals, definitions with the
type store, the output trace and the method bodies. `eval_ir` (IR), `reval` (resolved trees,
`lower/specs/Reval.antt`), the CLI and the lowering proofs all share it. At `7f00e9a` every Julia value
is an immutable tree, copied on read, and there is no heap. Since then #740's mutable-struct layers on
`main` have added one for mutable struct instances (Evidence, last group).

The heap touches two kinds of theorem differently. **Implementation contracts** (`eval_ir.rt`, `reval.rt`)
relate Rattle code to spec functions. **Spec theorems** (`lower/proofs/Refine.antt`, `Front.antt`) relate
two spec functions. Only the implementation will ever collect.

Milestones involved (`docs/SPEC.md:244-256`): **M8** heap and arrays (the collector, `Vector`, `String`,
`Symbol`, `Char`), then everything after it, since each later feature adds state. The parts touched:
SPEC.md's heap claims (`docs/SPEC.md:198-205`), `Process`, `Value`, the builtins' signatures, and the
relations `Agree` (`Refine.antt`) and `Matches` (`Front.antt`) in the lowering proofs.

## Problem

Four questions are best settled before the heap's first layer. The review measured three of them.
#740's mutable-struct layers have since settled part of two on `main` (Evidence, last group).

1. **SPEC.md's third heap claim leaves the model of a collection open.** "A collection leaves the model
   unchanged on everything reachable from the roots" (`docs/SPEC.md:205`) allows a model that loses
   unreachable objects. If the store's model is "what is physically held", a collection changes it. Each
   heap-touching state contract in `eval_ir.rt` then becomes "agrees on the reachable part", a relation that
   has to be a congruence for every heap operation. The spec theorems never see this, under either
   reading: `Agree` relates two spec states, and neither spec collects. The cost sits in the
   implementation's contracts, not in `Refine.antt`.
2. **The state has grown field by field.** A heap makes every array builtin need more of the state. The
   proof edits in past widenings followed from what the new field *meant* (`MatchesP` saying the bodies
   are empty, an `Option` to take apart), not from where records are built. Measured: a field with no
   meaning costs no proof edit today.
3. **There are almost no abstraction barriers.** Nearly every spec definition is `abbrev pub`, and no
   definition is shut. Measured, though, `Process`'s setters already isolate a new field. Only a few
   places unfold the globals' list operations: the implementations of `find`, `assign` and `define_const`,
   and two lemmas in `Front.antt`. `Refine.antt` doesn't. A barrier matters when a component's
   representation changes (globals per module at M11, the heap at M8), not when a field is added.
4. **One contract observes an internal that a faster engine might skip.** `spec.apply` interns a call
   tuple type and returns the grown type store. A dispatch cache whose hit skips interning would then not
   be equal to the spec, though no Julia program can tell. Measured: only `apply`'s own proof depends on it
   today.

## Evidence

- **SPEC.md's heap claims.** `docs/SPEC.md:198-205`: the store is "a finite map from handles to objects";
  "every handle that is reachable from the roots names a live object whose layout matches its type";
  "reads and writes act on the model as map lookup and update"; "a collection leaves the model unchanged
  on everything reachable from the roots". *Rechecked.* Claim 3 permits a changed model; it doesn't
  require one. `docs/SPEC.md:62-63` already says a verified program "can still abort when it runs out of
  stack or heap".
- **Contracts are equalities.** For example `call` (`eval/src/eval_ir.rt:313-315`):
  `ensures { m.new ≡ (spec.call_with … m.old).1 }`. 21 of `eval_ir.rt`'s 68 `ensures` have the form
  `m.new ≡`, as do 37 of `lower/src/reval.rt`'s 85 and 17 of `eval/src/eval.rt`'s 51. *Rechecked.*
- **Lowering relates two spec states by equality.** `Agree` (`lower/proofs/Refine.antt:100-103`) begins
  `Machine.process m ≡ rv.RState.process s`. Both are spec records: `Machine` from `EvalIr.antt`, `RState`
  from `Reval.antt`. `Refine.antt` is 5,078 lines. *Rechecked.*
- **What the widenings changed.** `bodies` came in 8b4e31f (29 files, 4 proof files). bd629e2 (17 files,
  4 proof files, about 147 proof lines) changed its type to an `Option`. 087f6c5 (21 files, 5 proof files,
  about 145 lines) added no state: it sent every builtin through `run_builtin`, which takes the whole
  process. In all three, the proof edits restate terms or follow the field's meaning, and none edits a
  hand-built `Process`. *Rechecked (`git show --stat`, and the proof diffs read).* seL4's experience: a
  cross-cutting feature cost 17–32% of the original proof effort, in proportion to the invariants it
  added. *From the proofeng report, not rechecked.*
- **No shut definitions.** In `crates/verne/*/specs/*.antt` (70 files, pattern `^ *abbrev pub `), 1,758
  definitions are `abbrev pub` and 77 are `unfoldable pub`. The 6 plain `pub` declarations are lemmas
  (`eval/specs/Monad.antt:44-80`), not definitions. In `eval/specs/Process.antt`, `find` (`:82`),
  `assign` (`:116`), `define_const` (`:122`), `set_defs` (`:127`), `set_globals` (`:130`) and `emit`
  (`:133`) are all `abbrev`. *Rechecked.*
- **`Process` is already built only in `Process.antt`.** Its six record literals are `start` and five
  setters there (`:80-142`). The code builds one at `process.rt:132` and one at `eval_ir.rt:349`. Outside
  their own files, the hand-built state records are a `Machine` in `eval/proofs/Calls.antt:107-109` and the
  tree evaluator's `State` in `Front.antt:2198`. *Rechecked.*
- **AnTT records have definitional η and update syntax.** `record r { f = a }` is the record whose other
  fields are `r`'s (`antt/docs/primer-language.md:254` in the Rattle checkout; `surface-syntax.md:374`), and
  "`f (record r { y = b }) ≡ f r` is `refl`" when `f` reads another field (`primer-language.md:287`). So a
  setter written that way names one field, and its projection laws are `refl`.
- **Opacity has failed here before, on rules with side conditions.** `docs/PITFALLS.md:89-92`: making
  `keeps` `unfoldable` "left 249 goals", because "the tactic doesn't discharge a rule's side conditions (the
  bounds)". `keeps` is a quantified predicate that 239 parser functions ensure. Projection laws have no
  side conditions, and spike 1 shows the tactic using them. *Rechecked.*
- **Rattle's own advice is mixed.** The `rattle` skill says to write `abbrev pub`. Its
  `references/large.md:11` says to "make large definitions `unfoldable` instead of `abbrev`" for checking
  speed. And `rattle/compiler/proving/derivation/README.md:76` says a tactic doesn't "unfold an
  `unfoldable` spec": add its equation as a lemma, or write `unfolding NAME`.
- **A `ghost` field is a claim, and a model sees only real fields.** "A ghost field is a claim about the
  real fields of its struct" (`rattle/compiler/proving/statements/README.md:390`). A model is a `λ` over the
  real fields (`rattle/docs/REFERENCE.md:262-270`). Data the code no longer holds can live in a `Seen<T>`
  field, "a snapshot that takes no space", so that "an invariant or a model can speak of a value that the
  code no longer has" (`REFERENCE.md:286`). Its safe constructor `Seen::of(&v)` needs the value
  (`library/core/src/cell/keyed_cell.rt:95-96`), and "a proof by hand can pick what it saw"
  (`docs/THREAT_MODEL_DETAILS.md:152`). *Read; spike 2 built it.*
- **Contracts observe interning, in one place.** `apply` (`eval/specs/EvalIr.antt:207-212`) computes
  `call_type (pr.Defs.store defs) fv vs` and puts the grown store into the machine
  (`with_process (pr.set_defs (d.with_store ty.0 defs) p) m`) before dispatching. `reval` has no `apply`.
  A type value `typ h …` carries a type-store handle (`base/specs/Lib.antt:37`), so skipping an interning
  shifts the handles in later values. *Rechecked.* #352 plans to key its cache "by the concrete argument
  tuple type", that is, after interning it.
- **Builtins already see the process.** Since 087f6c5, every evaluator runs a builtin through
  `run_builtin n vs p` (`eval/specs/Reflect.antt:67-70`). Its pure branch `b.call_full n vs` has two spec
  callers (`Reflect.antt:70`, and the tree evaluator's `Eval.antt:241`) and backs `builtins::call`
  (`eval/src/builtins.rt:1725`), which four places call. *Rechecked.*
- **The type store is append-only, and its lemmas use that** (`types/lemmas/Stable.antt`: `Prefix` at
  `:88`, `prefix-append`, `kinds-ext` at `:202`, `member-ext`). *Rechecked.* A heap is not prefix-monotone,
  because `store` mutates objects, collected or not.
- **Julia has cycles.** On 1.14.0-rc1, `v = Any[]; push!(v, v); println(v)` prints
  `Any[Any[#= circular reference @-1 =#]]`. *Rechecked.*
- **Values are copied on read.** Reading an 800-element tuple from a slot costs about 11 ns per element
  on the `verne` binary. *From the perf report, measured on a loaded machine; not rechecked.*
- **`objectid` is an address hash, and addresses are reused.** Julia's `objectid` of a mutable is
  `inthash(address)` (`src/builtins.c:573` at `v1.14.0-rc1`), so `Dict` order with mutable keys differs
  between processes: three runs printed `[3, 1, 4, 5, 2]`, `[3, 1, 2, 5, 4]` and `[5, 3, 4, 1, 2]`.
  Allocating 200,000 mutables with `GC.gc(false)` every 1,000, keeping only their ids, gave an id that an
  earlier, dead object had had 193,052 and 193,195 times in two runs (`docs/frontier/reviews/03/probe.jl`).
  *Rechecked.*

- **What `main` has built since (at `941d256`).** These are #740's mutable-struct layers, not M8.
  - #818: `Process` gains `heap : List Cell`, a `Cell` being a declaration, the type's name, and the
    fields' values (`eval/specs/Process.antt:73-86` there). Every setter lists it, and `alloc c p` appends
    `c` (`:93-95`). The code holds a `Vec<Cell>` whose model is that list. The commit changed 4 files (37+/11−) and
    no proof: "Lowering's refinement theorem compares whole processes (`Agree`) … both proofs pass
    unchanged".
  - #820: `Value` gains `ref d c n` (declaration, cell, name; `base/specs/Lib.antt:47`), so `typeof`
    needs no heap. `===` on refs compares the cells (`identical (ref d c n) (ref e k m) = eqb c k`,
    `:89`). Only `eval_ir`'s `new_cell` allocates (`EvalIr.antt:417-422`, `eval_ir.rt:786-796`).
    Neither `lower/specs` nor `lower/src` allocates.
  - #821: field reads and writes go through `call_process`, which takes the definitions and the heap
    together, and `setprop` writes a cell in place (`set h c …`). The tree evaluator's `State` gains
    `heap`, and `Front.antt`'s `Matches` gains a conjunct for it: 17 changed lines in `Front.antt`, one
    more component at each construction of the tuple.
  - #822: printing reads cells (`materialize`, with fuel). A cell met again inside itself, Julia's
    `#= circular reference @-1 =#`, isn't supported.
  - A ref whose cell isn't in the heap is `thrown unsupported` in the spec (`Reflect.antt:113-117`,
    `:144-151`), so no contract needs a validity precondition while the code holds every cell.
  - No collector, no `objectid`, no `Memory`, no `Array`. SPEC.md's heap claims and `apply`'s interning
    (`EvalIr.antt:212`) are unchanged. *Rechecked at `941d256`.*

- **What `main` has set since: the state-interface convention** (at `1bde1a2`; read, not built).
  - **#864** (closed 2026-12-23) moved every evaluator onto facts' FP library. Its final comment reads:
    "all three evaluators and lowering's run on facts' `State` monad (`Step`) … lenses (`zoom`,
    `magnify`), the trace as a Writer in the state (`tell_at`)". It cut 745 AnTT lines outside facts,
    and proof-check time didn't change. The maintainer's stated convention is "lawful lenses" and
    "classes as records with erased law fields". Where the prover forces another shape, "keep the
    idiomatic equation as a lemma".
  - **The lenses and zooms:**
    - `Lens` is a record with three law fields (`crates/rattle/facts/lemmas/Lens.antt:11-17`). The frame
      rule `keeps-zoom` (`:41-43`) says an action zoomed into one part keeps any measure of the state
      that setting the part doesn't change.
    - Six lenses: `process_dh`, the definitions and heap (`eval/specs/Process.antt:97-104`);
      `process_trace` (`:167-174`); `machine_process` (`eval/specs/EvalIr.antt:82-89`); `state_trace`
      and `state_dh` (`eval/specs/Eval.antt:79`, `:101`); and `process_lens` (`lower/specs/Reval.antt:144-151`).
      Each is an `abbrev` record literal whose laws are `refl`.
    - Ten definitions are zooms: `EvalIr.antt:143`, `:259`, `:318`, `:338`, `:349` and `:373`;
      `Reval.antt:154`, `:300` and `:486`; and `run_builtin_at` (`eval/specs/Reflect.antt:309-315`). The
      last one, generic over the lens, is the one builtin runner of all three evaluators (#906).
    - reval's locals are set through facts' `Indexed` instance `list-indexed` (`Reval.antt:128-129`,
      `:479-482`).
    - The tactic computes through all of these. `invoke-machine` is `refl` "by computation"
      (`eval/proofs/EvalIr.antt:67-71`), and reval's "the locals keep their length" lemmas are one line
      each by `keeps-zoom` (`lower/proofs/RevalLen.antt:55`, `:243`).
  - **#910** (open): "the default tactic doesn't see through a lens's or an instance's projections".
    - Repro: with `emit e p` defined as `tell_at process_trace list-semigroup (e ∷ []) p`, "`eval-emit`
      and `eval_ir-run_program` are then left with open goals". "With the body written as the record
      update it computes to", they prove.
    - An `instance` can't be unfolded outside its module (`list-semigroup cannot be unfolded here`),
      "so every use needs a bridge lemma".
    - `list-semigroup` is declared `instance pub`, not `instance abbrev pub` (`facts/lemmas/Zoo.antt:141`).
      AnTT's primer: "An instance is abstract like any definition: mark it `abbrev` too if its fields are
      to compute" (`antt/docs/primer-language.md:194`). So the repro mixes a lens with an instance
      that is abstract by design, and the lens half alone isn't shown to fail. *Read; not built.*
    - Workaround: "keep the record-literal definitions, and state the idiomatic form as a lemma
      (`emit-tell`, `raised-tell`)". So `emit` stays a literal, beside
      `emit-tell : emit e p ≡ tell_at process_trace …` (`Process.antt:183-185`).
    - Nothing uses `emit-tell`, `emit_all-tell` or `raised-tell` yet (`Process.antt:184-188`,
      `Eval.antt:93-94`, `:114-115`; `git grep` finds no other mention). The lenses `process_trace` and
      `state_trace` exist only for them.
    - It asks for "rule matching and `grind` up to unfolding `abbrev` heads and projections of `abbrev`
      records". No Rattle issue was filed ("notes only, per the current no-Rattle-edits rule").
  - **#911** (open): with `steps` defined as `foldM st-core …`, "`grind` stopped at its own limit of
    depth" on a one-statement list. Workaround: `steps` keeps its own recursion, and `steps-foldM` is a
    lemma. Nothing was filed upstream.
  - **ADR 0003** (`1bde1a2`, #941; `adr/0003-build-our-own-surface/README.md`): "Where Rattle's exported
    surface limits us, Verne rebuilds a clean library as its own surface … which reuses Rattle's
    machinery internally". "Gaps only Rattle can close are filed upstream." Its first precedent is
    `crates/rattle/facts`. It names neither lenses nor #910 nor #911. `AGENTS.md:79-81` points to it.
  - **facts' own rules:** "a lens that a spec computes through is an `abbrev`", and "instances are
    opaque, so a module that needs one's insides cites a lemma proved beside it"
    (`crates/rattle/facts/README.md:185`, `:167-168`).
  - **What isn't `abbrev` in facts.** Plain `pub`: `compose` (`Lens.antt:24`), `lens-affine` (`:64`) and
    `seq-indexed` (`Sequence.antt:103`). `instance pub` without `abbrev`: `list-semigroup` and
    `list-monoid` (`Zoo.antt:141`, `:177`). The tactic can't compute through these, so it can't compute
    through a composite lens either. Those that are `abbrev` include `zoom`, `over`, `tell_at`,
    `magnify`, `st-core` and `list-indexed`.
  - **Update syntax is the literal.** "`record r { f = a }` is the literal whose other fields are those
    of `r`" (`antt/docs/primer-language.md:254` in the Rattle checkout at `3237c1496`). Goals print such a
    literal back as an update (`primer-goals.md:366`).
    - The elaborator agrees (`antt/crates/antt-refiner/src/record.rs`). When the updated term is a
      variable, or a projection of one, `update_now` builds the record directly (`:673-679`), each kept
      field as the projection `r.f` (`field`, `:134-142`). That equals a hand literal's `Process.globals p`
      once the projection function is unfolded.
    - Any other updated term is bound by a `let` first (`:680-687`), which is a different term. Every
      setter updates a variable.
    - Verne uses it in 100 lines of 13 `.antt` files, 42 of them in `syntax/specs/Parse.antt`, for
      example `without_where ctx = record ctx { where_enabled = false }` (`:79`). The code's
      `without_where` proves `result ≡ spec.without_where ctx` against it (`syntax/src/parser.rt:929-931`).
    - It isn't used for any state record: all 36 of their AnTT literals list every field.
  - **#909** deleted facts' `Map` (148 lines) and `Vector` as "imported by nothing", on the same day
    (`f7dff84`).
  - **Record literals by record** (specs and proofs; the code's `impl Model` literal and struct literals
    are counted apart):

    | Record | Defined at | Literals | Outside its file |
    |---|---|---|---|
    | `Process` | `Process.antt:82` | 9: `set_dh`, `alloc`, `start`, `set_defs`, `set_globals`, `process_trace`'s `set`, `emit`, `emit_all`, `with_bodies` (`:94-192`) | none |
    | `Defs` | `Process.antt:66` | 5: `start_defs` (`:73`); `declare_defs`, `with_store`, `define_defs` (`Define.antt:53`, `:60`, `:67`); `new_type`'s `defs2` (`EvalIr.antt:378`) | 4, in specs |
    | `Machine` | `EvalIr.antt:53` | 8: `entry`, `put_slot`, `put_value`, `with_process`, `with_world`, `call_entry` (`:62-184`); `callee-runs` (`eval/proofs/Calls.antt:107`, `:109`) | 2, in a proof |
    | `Frame` | `EvalIr.antt:49` | 4, inside `entry`, `put_slot`, `put_value`, `call_entry` | none |
    | `RState` | `Reval.antt:82` | 3: `with_locals`, `with_process` (`:132`, `:135`); `state0` (`lower/proofs/Refine.antt:4918`) | 1, in a proof |
    | eval's `State` | `Eval.antt:57` | 7: `set_global`, `state_trace`'s `set`, `emit`, `with_dh`, `raised`, `run`'s start (`:75-373`); `s0` (`lower/proofs/Front.antt:2078`) | 1, in a proof |

    `Process` had 6 at `7f00e9a` and 8 at `4b500b9`. *Counted by a brace-matching script and checked by
    `git grep`.*

## Proposal

Four decisions, then smaller rules. Each says what the review changed, and what `main` has done since.

1. **The spec heap only grows.** Collection is a property of the representation: `collect` keeps the
   store's history equal and keeps everything reachable present. Replace SPEC.md's third heap claim with
   "a collection never changes the model; every object reachable from the roots stays present". *Kept;
   mechanism replaced (below). `main` has the spec half: cells are only appended. The code keeps every
   cell, so the collection half is still to decide.*
2. **The heap lives in `Process`.** Its primitive objects are **`Memory`** (a sequence of possibly
   unassigned values) and **struct instances**. `Array` is a mutable struct over a `Memory`, as upstream
   Julia builds it (`base/boot.jl:82-84`, in comments, since C defines it). Immutables stay values:
   tuples, strings (#744), symbols and immutable structs never go on the heap. *Kept. Taken on `main`
   for struct instances (#818, #820), with every field assigned; `Memory` and `Array` are still to come.*
3. **State is reached through lenses, and state records are written with record update syntax.**
   - A state record is made from nothing only where a new one starts (a run's start, a callee's first
     frame), in the file that defines it.
   - Every other value of it is an existing value with some fields replaced, `record p { f = x }`. A
     lens's `set` is written the same way.
   - An action on one part of the state is a `zoom` through that part's lens.
   - A definition is written in its idiomatic form, as #864 asks. Where the prover forces another shape
     (#910, #911), it keeps a body that computes to native operations and record literals, and its
     idiomatic form, or its interface's laws, are lemmas beside it.

   *Replaced twice.* The draft made `unfoldable`, with laws, every component that would be re-represented.
   The review replaced that with setters written with update syntax. This phase adds `main`'s lenses
   (#864). It also drops the heap's record of operations as a form that specs compute through (#910,
   #911; Interfaces). `main` uses lenses, but every setter and every lens's `set` there still lists
   every field.
4. **Two observation levels.** Inside the semantics stack (`reval` ⇄ `eval_ir`), processes stay *equal*:
   `reval` allocates exactly where the IR does, in order. Below the spec (caches, compiled paths, any
   backend), the obligation is `agrees`. *Kept, narrowed: `apply`'s interning is decided on its own, and
   #352 doesn't need `agrees`. On `main`, `Agree` covers the heap with no proof edit, since only
   `eval_ir` allocates and `reval` reaches cells only through `call_process`.*

### The heap (`eval/specs/Heap.antt`, later `crates/heap`)

- `Heap` is a sequence of objects indexed by **serial handle** (`u64`), never reused. `alloc` appends;
  `load` and `store` look up and update. There is no `free`.
- Objects: `memory (List (Option Value))` and `instance type (List (Option Value))`. A `Memory` of an
  isbits type is never `none` (Julia gives arbitrary bits; Verne picks zero), and its packed layout is the
  implementation's business. `Value` gains `ref ℕ`. `===` is handle equality for mutables and stays
  structural for immutables (`I(1, a) === I(1, b)` is `false` for distinct mutables `a` and `b`, in
  `probe.jl`). Immutables can't form cycles without a mutable between them.
- *At `1bde1a2` the objects are `main`'s, not the draft's.* A heap object is a `pr.Cell`, `{ decl; name;
  fields : List Value }` with every field assigned (`Process.antt:77-80`), and a mutable is
  `ref decl cell name` (`base/specs/Lib.antt:50`). The spec's heap is `Process.heap`, and the code's store
  goes in a `heap` crate with `heap/specs/Heap.antt` ("The collector", below). The draft's
  `eval/specs/Heap.antt`, its `memory` and `instance` objects and `ref ℕ` were never built.
- **M8's `Memory` changes the heap's element type.** `Cell` has no case for a `Memory`, whose elements may
  be unassigned. Adding one changes `heap : List Cell` in the spec, and every spec that reads cells with
  it: 20 spec lines in `Process.antt`, `Reflect.antt` and `Eval.antt` name `Cell` or its fields (`git
  grep` at `1bde1a2`), as do 2 proof lines and cell literals such as `Reflect.antt:239`.
  - That is a new kind of object, not a new representation. A record of heap operations, (a), would change
    with it too, since a `Memory` needs reads and writes of its own. So it is no argument for a barrier
    now.
  - *Where `Memory` goes is M8's to decide:* a `data` of objects with an instance case and a memory case,
    or a `Cell` whose fields are `Option Value`.
- **The witness is a `Vec<Seen<Obj>>`, not a ghost field.** The implementation's `Store` holds
  `history: Vec<Seen<Obj>>` (zero bytes per entry), the objects it still keeps, and a serial → slot map
  whose empty parts are dropped. A flat `Vec` indexed by serial would leak about 8 bytes for every
  allocation ever made. `alloc` pushes `Seen::of(&obj)`. `store` replaces entry `h` with a snapshot of the
  updated object, which validity says is present. `collect` never touches `history`.
- **Presence is in the store's model, and projected out of the spec's.** The store's model is
  `record { objects : Heap; present : handles }`, and `Process`'s implementation model gives the spec only
  `objects`. A total `load` requires its handle present, which a model that is only the history can't
  express: spike 2's `load` could promise only "if it returns `v`, the model has `v`". Spike 2b puts
  presence in the model, and then a client needs no proof by hand (Experiment). The heap research's
  R5 named this precondition; the draft dropped it. So each heap-touching `eval_ir.rt` contract becomes
  `spec_of m.new ≡ spec.f (spec_of m.old)` plus a validity clause, *everything reachable from the roots is
  present*. Validity can be a ghost field of `Machine`, assumed on entry and proved after each write. That
  takes one preservation lemma per heap-touching spec operation. Validity is a unary predicate, so there is
  no congruence to prove.
  - *Forecast, at `1bde1a2`:* the code functions that would carry it are the seven in `reflect.rt` that
    read or write cells: `cell_field`, `getprop`, `setprop`, `call_process` and `run_builtin` (`:390`,
    `:402`, `:483`, `:514`, `:537`), and `materialize` and `materialize_all` (`:581`, `:616`). Add
    `new_cell` (`eval_ir.rt:787`), the tree evaluator's `named_call` (`eval.rt:358`), and the run loop's
    invariant.
  - In the spec, the heap is now reached in two places only: `run_builtin_at`, through the lens
    `process_dh` or `state_dh` (`Reflect.antt:309-315`), and `alloc`, from `new_cell` (`Process.antt:107-109`).
  - Until something collects, the spec's `unsupported` branch for a missing cell makes validity
    unnecessary.
- `collect(store, roots)` ensures `objects.new ≡ objects.old`, `present.new ⊆ present.old`, and
  `reachable(objects, roots) ⊆ present.new`. Roots are a spec function of the machine (RFC 02). Collection
  happens only where every live value is in a root, so validity holds between safe points by those
  lemmas.
  - Today that means between top-level statements. After RFC 02 it means the head of `s_run`'s loop
    (below, "The collector").
  - The marker works from a worklist. Recursion over a long chain of objects would overflow the native
    stack, as deep calls already do (`docs/PITFALLS.md:180-184`).
- **Completeness** (unreachable objects are reclaimed) is a separate, tested claim. Otherwise a collector
  that does nothing meets the contract.
- `WeakRef`, finalizers, and `WeakKeyDict` (which Base builds on `WeakRef`) stay unsupported. They make
  collection observable (Hallett and Kfoury; Fridlender et al. on Lua), and `probe.jl` confirms it: a dead
  `WeakRef` reads `nothing` after `GC.gc()`, and a finalizer runs. If upstream Base ever needs them, the
  spec takes a collection oracle, and only those operations change. `OutOfMemoryError` stays "may abort"
  (SPEC.md:62-63). `@allocated`, `Base.summarysize` (88 for `Any[1,2,3]`) and the `GC` statistics are
  outside fidelity (RFC 08).

**The collector, as designed in this phase (item 2; nothing built).** Under the recommended style
(Interfaces), the spec's heap stays a part of the process, and the code's store is a library with
contracts.
- **The spec.**
  - `Process.heap : List Cell` stays as it is. Process operations reach it through `process_dh`
    (`Process.antt:97-104`), and a cell by its handle through native `get_elem?` and `set`, as `setprop`
    does now (`Reflect.antt:238-239`).
  - Those are exactly the parts of facts' `list-indexed` (`crates/rattle/facts/lemmas/Sequence.antt:79-89`,
    `ix-other` at `:88`), which reval's locals already use. So `Indexed`'s laws give "a store at one
    handle leaves every other" as a lemma, with no new definition.
  - `heap/specs/Heap.antt` adds `Reach objects roots h`, an inductive: a `ref` to `h` in a root, or in a
    field of a cell that is reached. It adds no operation that specs compute through.
- **The code**, in a new crate `heap` (ADR 0003's "our own surface", over Rattle's `Vec` and `Seen`):
  - A `Store` with `history: Vec<Seen<Cell>>` and a serial → slot map.
  - Its model is `record { objects : List Cell; present : ℕ → Bool }`.
  - `alloc(c)` ensures `objects.new ≡ objects.old ++ (c ∷ [])` and the result present.
  - `load(h)` requires `present h` and returns object `h`.
  - `store(h, c)` requires `present h` and ensures `objects.new ≡ set objects.old h c`, with presence
    unchanged.
  - `collect(roots)` ensures `objects.new ≡ objects.old`, `present.new ⊆ present.old` and
    `Reach objects.old roots ⊆ present.new`.
  - `Cell` moves into `heap`, rather than the store being generic in its object, because `Reach` must
    read a cell's fields (`Value`s holding `ref`s). *Inferred; the build phase may find a generic store
    with a "children" function as cheap.*
  - `Process`'s code field `heap: Vec<Cell>` (`process.rt:126`) becomes a `Store`, whose model gives the
    spec only `objects`.
- **Where it is called, before RFC 02:** in `run_stmts` (`lower/src/run.rt:204`), between top-level
  statements, and never inside a call. `run_callee` keeps the caller's frame in a Rust local while the
  callee runs (`eval_ir.rt:542-556`), where no marker can see it.
  - The roots there are Main's globals and `last`, the previous statement's value, which `run_stmts`
    carries to the end and which can be a `ref` (`run.rt:209`, `:223`, `:232`).
  - The trace adds none today. An `uncaught` event's exception can hold `Value`s (`method_error`'s
    arguments, `base/specs/Lib.antt:112`), but `run_one` pushes it and the run stops (`run.rt:183-186`,
    `:226`, `:235`). Its values become roots only if a session runs on after an error (M11's REPL), unless
    RFC 02's rule "events carry bytes" lands first.
- **What RFC 02's frames as data give it** (from `rfc/02` at `33601eb`, `eval/specs/EvalIr.antt:660-673`):
  `State` holds the running `Machine` and `callers : List Suspended`, and each suspended caller has its
  `frame`.
  - So the roots become a plain function of `State`: the globals, and every frame's slots and statement
    values, the running one's and each caller's (with `last` between statements).
  - The safe point becomes `s_run`'s loop head, so collection can run inside calls.
  - A lens `state_machine : Lens State Machine` would make "a step leaves the callers as they were" an
    instance of `keeps-zoom`. *Inferred.*
- **Validity under lenses.** Validity says that every handle reachable from the roots is present.
  - An action zoomed into a part that holds neither the heap nor a root keeps it by `keeps-zoom`, with no
    lemma. Those parts are the definitions and the trace once it carries bytes.
  - Today `declare_m`, `define_vals`, `new_type` and `apply_type_m` zoom through `machine_process`, the
    whole process. They would need a `machine_defs` lens, written as an `abbrev` record literal with
    the `set` `λ d m. record m { process.defs = d }`, since facts' `compose` is plain `pub`
    (`Lens.antt:24`).
  - Preservation lemmas remain for the actions that write the heap or a root: `new_cell`, `setprop`
    (once, inside `run_builtin_at`, for all three evaluators), `put_slot`, `put_value`, and `store` to a
    global. *Forecast: five lemmas.*

### Interfaces

**This phase's recommendation** (2026-12-23; read at `1bde1a2`, nothing built):
- Reach state through lenses and zooms.
- Write every setter, and every lens's `set`, with record update syntax.
- Keep an interface's laws as lemmas beside definitions that compute.

That is style (b) below, written in style (c). The laws that style (a) would have kept in a record's
fields are kept too, as lemmas or as the code store's contracts, without the record.
- Add a lens only where an action zooms through it or a frame lemma uses it. The maintainer's scope for
  #864's follow-ups is "borrow from the FP stack only where it is useful to us … no machinery we don't
  use" (#919).
- (a)'s laws go on the code's `Store`, as its contracts, and in the spec as lemmas such as `Indexed`'s
  `ix-other`.

The three styles follow, each with what #910, #911 and ADR 0003 do to it.

- **(a) A record of heap operations with law fields** (`alloc`, `load`, `store`, `reachable`, `collect`,
  and laws such as load after store), with the list model as its instance, which specs compute through.
  The draft and the review gave this as the form for a change of representation.
  - **The case against it is the heap's, more than #910's.**
    - A heap has one instance, and its spec representation doesn't change (below). Law fields pay only
      for clients that are generic over the record.
    - As an `abbrev` record, the operations compute, as `list-indexed`'s do for reval's locals. But then
      the tactic proves through the list functions and plain list lemmas, never through the law fields:
      the record is `list-indexed` under another name.
    - As an `instance`, for instance search, it is abstract by design, and every operation needs a bridge
      lemma, as `list-<>` does. That is the half of #910 its repro shows. The lens half isn't shown to
      fail (Evidence).
    - Side conditions aren't the obstacle. In spike 2b the tactic applied a law with a `k ≢ h`
      condition in a client, given the `k ≢ h` from two `alloc`s (Experiment).
  - **#911 falls here too,** if the operations are generic over the record, as `foldM` over `st-core`
    was.
  - **ADR 0003** would make the record ours to shape. As an instance, the library would have to ship a
    bridge lemma for each operation and each shape of use. A gap left in the tactic is Rattle's: "gaps
    only Rattle can close are filed upstream". A foundation library also owes layered docs and tested
    laws, here for a class with one instance. #909 deleted facts' unused `Map` on the same day for less.
  - What it would buy, a barrier in the spec for a change of representation, isn't needed (below).
  - #864's convention, "classes as records with erased law fields", is this form for *classes*. facts
    follows it (`MonadCore`, `Semigroup`), and its README already tells a module that needs an
    instance's insides to cite a lemma proved beside it (`facts/README.md:167-168`). A heap isn't a
    class: it has one instance.
- **(b) Lenses and zooms,** as `main` has done since #864.
  - **On `main`, and proving:** 6 lenses, 10 zooms, and reval's locals through `Indexed` (Evidence).
    `invoke-machine` is `refl`, and no zoomed contract needed an answer by hand. The lenses are `abbrev`
    record literals with `refl` laws, as facts' rule asks (`facts/README.md:185`).
  - **Its payoff is measured but modest so far.** `keeps-zoom` has two uses, each one line
    (`RevalLen.antt:55`, `:243`). The trace's two lenses carry no proof yet: only the unused `emit-tell`
    lemmas mention them.
  - **A hidden cost:** a lens's `set` can be one more literal that lists every field. Two of the six
    are (`Process.antt:170`, `Eval.antt:82`), and the other four call a setter. #864 added the 9th
    `Process` literal this way, so it made a new field dearer. Update syntax takes that cost back.
  - **#910** touched (b) only where a definition also went through an *instance*
    (`tell_at … list-semigroup`). Its workaround is in place: `emit` stays a literal, and `emit-tell`
    relates it to `tell_at` (`Process.antt:183-188`).
  - **#911** doesn't touch it: no zoom computes through `MonadCore`.
  - **A risk to write down:** facts' `compose` is plain `pub` (`Lens.antt:24`), so a spec can't compute
    through a composite lens. Nor can it compute through `lens-affine` or `seq-indexed` (Evidence). Write
    a part of a part as its own `abbrev` lens, whose `set` is a dotted update: for example
    `λ d m. record m { process.defs = d }` (`primer-language.md:256`).
  - **ADR 0003:** (b) is already the ADR's route. facts is its first precedent, and `Lens`, `Affine`,
    `Indexed`, `zoom`, `keeps-zoom`, `magnify` and `tell_at` are in it. For the heap the route adds only
    the code side's `heap` crate.
  - **What it buys is the frame rule.** An action zoomed into a part keeps every measure that the rest
    of the state determines, with no lemma per action. That serves RFC 10's fuel field, and validity
    (The heap, "The collector").
- **(c) Setters written with record update syntax** (decision 3, as the review measured it).
  - **#910 and #911 have nothing in it to fail on.** An update of a variable, or of a field of one,
    elaborates to the literal, with each kept field the projection `p.f` (Evidence). That equals the hand literal's
    `Process.globals p` once the projection function is unfolded. The setter's name, and so every rule's
    head, stays the same. That explains spike 1's result: no proof edit (`fda7025`).
  - **Already on `main`:** 42 record updates in `syntax/specs/Parse.antt`, 12 of them whole setters.
    The parser's contracts prove against them (`parser.rt:929-931`).
  - **What it buys:** a new field touches only the record, its start and the code's struct and model
    (8+/3− at `7f00e9a`, `0c457c9`).
  - **ADR 0003** adds nothing: AnTT's update syntax isn't a thin surface. A presubmit check would match
    the ADR's "misuse and unfindability treated as defects"
    (`adr/0003-build-our-own-surface/README.md:27-28`). It is optional. Scoped to the six state records, it would flag two things: one made from nothing
    outside its own file, and an update of one that isn't a variable or a field of one, which elaborates
    to a `let`. Other records may update compound terms, as `Parse.antt:1902` and `:1940` do.
  - It isn't an alternative to (b). A lens's `set` is a setter and should be written the same way;
    `process_trace`'s `set` lists all five fields today (`Process.antt:170`).

**Why not (a) for the heap: its representation changes below the model.**
- Decision 1 keeps the spec's `heap : List Cell`, which is only appended to. Collection, presence, the
  history and the slot map belong to the code's `Store`, and the code's `Process` model projects only
  `objects`. So no spec term changes when the heap's representation does. (M8's `Memory` changes what
  the heap holds, not how: The heap.)
- The barrier that (a) was meant to be is the Rattle module boundary of the `heap` crate. Spike 2b's
  clients needed only the store's contracts.
- Where a spec representation does change (M11's per-module globals, if the spec doesn't keep one list
  with a module key), the review's measured route stands, below.

**The rule** (decision 3) goes into `AGENTS.md`; Would become quotes it. Apply it to `Process`, `Defs`,
`Machine`, `Frame` and `RState` (Follow-up work, item 1). The tree evaluator's `State` comes under it
when a change next reaches it. ADR 0008 (proposed, `rfc/04` at `9c2c82f`) freezes the tree evaluator at
M4's forms, so no new form adds a field to it. The setters stay `abbrev pub`, so the rule doesn't
conflict with the Rattle skill.

- **Shut a component only to change its spec representation.** When globals become per-module (M11), make
  that component's operations `unfoldable pub` with laws, in the same change.
  - Measured on the globals: 55+/8− in 5 files.
  - The component's own implementation proofs take `unfolding` lines, or a module's rule set of its
    clauses. Other crates use projection laws, which the tactic applies.
  - Laws with side conditions (`find m (assign n v gs) ≡ find m gs` when `m ≠ n`) are the `keeps` case.
    Spike 2b tried one, `drop_object`'s "every slot but `h` unchanged", and the tactic applied it in a
    client, given the `k ≢ h` from two `alloc`s.
  - Don't shut setters. A shut setter needs one more law for each new field (measured: four contracts
    were refused until `set_globals-pad` existed).
- **`Matches` and `Agree` as records with named fields** (#804 item 4) help with any new conjunct, heap or
  not. This is independent of the heap.
- **Builtins:** nothing to do now. `run_builtin_at` passes every builtin the heap it reads, through
  `magnify` and `heap_args` (`Reflect.antt:309-315`). `call_full` now has one spec caller
  (`Reflect.antt:313`), not two (#906).

**What would change the answer.** These are asks of Rattle, written down here and not filed (#910 and
#911 are "notes only"). Neither is needed for the recommendation.
- **First, a Verne-side experiment, before any ask of #910.** Mark `list-semigroup` and `list-monoid`
  `instance abbrev pub` (`Zoo.antt:141`, `:177`), and retry #903's definition of `emit` as
  `tell_at process_trace list-semigroup …` against `eval-emit` and `eval_ir-run_program`. One build.
  *Inferred:* the instance half of #910 is AnTT working as documented (`primer-language.md:194`).
- **Extending #910, only if that still fails:** rule matching and `grind` reduce a projection of an
  `abbrev` record literal reached by unfolding a definition, before matching (`Lens.set process_trace …`
  inside `tell_at`). File it with a repro that has no instance in it. Then a rule stated over native `set` and `get_elem?`
  (facts' `ix-other-list`) would also fire on a goal written through `Affine.set (Indexed.ix H k)`. (a)
  would then prove as written, and so would `tell_at` as `emit`'s definition.
- **Extending #911, as filed:** don't count reductions through an `abbrev` record's projections
  (`MonadCore.bind st-core`) toward `grind`'s depth limit. Then combinators that are generic over a heap
  record would compute. It matters only for definitions written with `Control`'s combinators.

### Observation levels

- **A rule for SPEC.md:** `reval` performs every allocation the lowered IR performs, in order. This is
  achievable because only mutables live on the heap. Lowering's temporaries for splatting, destructuring,
  varargs and keywords are tuples and named tuples, which are values. The one mutable that lowering
  introduces is `Core.Box`, for a captured variable that is assigned. So the rule needs the boxing decision
  made in scope resolution, which both semantics share, and not in the linearizer. A property test
  compares whole heaps, not only globals.
- **`apply`'s interning** is decided on its own, before `reval` covers user calls (RFC 04), while only
  `apply`'s proof depends on it (spike 3). One choice keeps it: a cache interns the tuple, as #352 plans,
  and its hits stay equal. The other interns for dispatch only and returns the caller's store, or
  dispatches on a list of argument types so that a call interns nothing. That frees caches and backends
  from matching the store, and costs `apply`'s implementation a scratch store.
- **Keep the interning: this phase's choice, by reading.** `apply` still interns the call's tuple type
  into the caller's store and returns it (`EvalIr.antt:217-244` at `1bde1a2`: `m2` at `:222`, and the
  ambiguity branch at `:241`). Its shape hasn't changed since `7f00e9a` (`:207-234` there), and spike 3's
  two answers are still `eval/proofs/Calls.antt:45` and `:72`.
  - Keeping it costs nothing now. RFC 10's review found that a cache hit that still interns the key
    "leaves exactly the store the spec does, since interning a type already present doesn't grow it".
    Its stage 1 indexes the interning (`review/rfc-10`, `10-performance-runway.md:27-29`, `:384-392`).
  - Only engines that skip interning, or intern in another order, need the other side, at RFC 10's stage
    3. They need `agrees` for heap handles anyway.
  - The cost of keeping falls on RFC 04. Once reval covers user calls, `Agree` needs reval's process to
    intern the same types in the same order. Route reval's user calls through one dispatch function
    shared with `apply` (`call_type`, `dp.dispatch` and the store it leaves). #906 made `run_builtin_at`
    the one builtin runner in the same way, so `Agree` splits on it once and the interning matches by
    construction. *Forecast: no interning lemma in `Refine.antt`.*
  - The other side stays described, and is the one to build if a stage-3 engine comes before RFC 04's
    user calls. Its spec change is `21c8a22` on `review/rfc-03`. Its cost is forecast at under 150 lines
    and 2–3 builds of `eval`.
- **`agrees p q`** is for backends (#353), and for any cache that skips work the spec does. It means equal
  traces and endings, with globals and definitions equal up to an embedding of heap handles. That is
  CompCert's memory injection, a congruence the backend's proof carries. Nothing in M8 needs it.

### Smaller rules

- **`Value`'s code representation is hidden behind its model.** Strings (#744), tuples, instances and
  names get shared payloads, so a slot read doesn't deep-copy.
- **`objectid` of a mutable is a spec parameter** (`ids : ℕ → ℕ`, injective), not the serial handle. A
  program theorem must not depend on it, and conformance must not print it. Injective is stricter than
  Julia, which reuses the ids of dead objects. An implementation meets it by deriving the id from the
  serial. *Forecast:* if values hold slots rather than serials, that costs a word per live object. Hashes
  of immutables, strings and symbols must match Julia bit for bit (RFC 08, RFC 09).
  - RFC 08 has since set type hashes to Profile on 1.14 and Exact from 1.15 (#65077). Profile comes from
    the reference image's module build ids, with a `build_id` parameter needed for modules made at run
    time on 1.14 only (`rfc/08`, `08-fidelity-charter.md:321`; log, 08 → 03). Only immutable instances
    hash through a build id, so the heap's mutables, hashed by `objectid`, aren't affected.
- **Keep the type store and the heap separate.** The type store's lemmas rest on append-only growth, and
  the heap mutates its objects.

## Alternatives

- **The collector in the spec** (CakeML's `wordLang`). Needed there because addresses are real. Verne's
  handles are abstract, so equality can replace CakeML's isomorphism.
- **Reachable-part equivalence or renaming** (Myreen, VSTTE 2010; CertiGC, Wang, Stark and Appel, arXiv
  2609.13186). Right for a moving collector over shared addresses. Here it would land on `eval_ir.rt`'s
  heap-touching contracts, as a congruence for every heap operation, and not on `Refine.antt`.
- **No witness, and an existential in the run loop's invariant** ("some history agrees with what is
  held"). The contracts then relate the store to a spec heap passed as a ghost argument, which is the same
  relation by another road. The `Seen` history is simpler, and spike 2 showed it costs no memory.
- **A ghost history built by a proof by hand** (since a `Seen` "can pick what it saw"). It works without a
  value to snapshot, but puts every update under a hand proof. `Seen::of` on the object at hand is enough
  here.
- **Reference counting.** Cycles are ordinary in Julia (see Evidence), so a tracing backup is needed
  anyway.
- **Everything opaque, or every component that will be re-represented opaque from now on** (the RFC's
  decision 3). In spike 1 the barrier cost little and the tactic used projection laws, but it made a new
  field dearer and buys nothing until a representation changes. The `keeps` case (rules with side
  conditions) is untested.
- **The heap's operations as a record with law fields that specs compute through** (style (a), the
  draft's and the review's form for a change of representation). The change of representation it was
  for happens below the model, and a heap has one instance (Interfaces). As an `instance` it is abstract
  by design. Its laws live as lemmas and as the store's contracts. The two asks under Interfaces would
  make it provable as an instance.
- **Setters by update syntax without lenses** (style (c) alone, the review's rule). It gives a new field
  for free, but not the frame rule. `main` has moved past it, with zooms and `keeps-zoom` (two
  one-line uses, `RevalLen.antt:55`, `:243`). Update syntax alone would keep those two by `refl` as well,
  since `with_process` would replace the process and nothing else *(inferred)*. What lenses add is one rule
  for every action.
- **Full CertiKOS layering with contextual refinement.** Far more machinery than one interpreter needs.

## Experiment

The three spikes the RFC proposed, and spike 2b, as the review ran them on `7f00e9a`. Builds ran on
cores 16–31. Everything below was measured unless it says *forecast*.

1. **The barrier, measured (run).** A cold build of `eval`, `lower` and `cli` took 715 s, mostly Rattle's
   `core` and `std`; a warm one after a comment in `Process.antt` took 26 s.
   - *A field with no meaning, no barrier* (a1257a8, made by `docs/frontier/reviews/03/dummy_field.py`):
     `bazel build` of `eval`, `lower` and `cli` passes with no proof edit. 13 lines added and 8 removed, in
     `Process.antt`, `process.rt` and `eval_ir.rt`. A plant (`emit_all` setting the field to 0) is refused,
     so the proofs do see the field.
   - *The barrier* (63d6fb9): `find`, `assign`, `define_const` and `set_globals` made `unfoldable pub`. Over
     two rounds the build refused 16 places. In `eval`: the six answers for `assign`'s and `define_const`'s
     loops, three goals of `find`'s implementation, and three `eval_ir` contracts (`store`, `declare_stmt`,
     `new_type`). In `lower`: `find-globals_of`, `assign-globals_of` and `store-agrees` (`Front.antt`) and
     `reval-store_global`. The fix-up: `unfolding` lines in the implementations' answers and the two
     `Front.antt` lemmas; `find`'s two clauses as lemmas in a `process-default_tactic` rule set; and four
     projection laws for `set_globals` in both crates' rule sets. 55 lines added and 8 removed, in 5 files.
     `Refine.antt` needed nothing.
   - *The field behind the barrier* (b3d4e8a): four contracts were refused until the shut setter had a law
     for the new field. Then 21 lines added and 12 removed, in 5 files.
   - *Setters by record update syntax* (fda7025, then 0c457c9, made by `update_syntax.py`): the rewrite
     passes with no proof edit, and the field then costs 8 lines added and 3 removed, in 3 files.
   - *Rebuild times, retaken* (`docs/frontier/reviews/03/timing.sh`, `timing.out`; `--jobs=4`, load 12
     to 20 by `uptime`, four Bazel servers on the machine). Each variant was rebuilt three times after a
     comment line was added to `Process.antt`: base 15.6, 16.0 and 14.7 s; barrier 16.0, 15.0 and 15.0 s;
     update syntax 18.0, 16.9 and 22.9 s. Rattle rechecks only the declarations that changed, so these
     times are mostly Bazel's and show no difference between the variants. The earlier 47–81 s, at load
     70 to 80, were the same kind of rebuild. Rattle's Bazel rules report no step counts: the cached
     records hold only the limits (`--@ limits steps 50000000`), and `antt report` would need the
     generated project outside Bazel.
   - **Against the RFC's own test:** the tactic can use the laws, and the fix-up is well under a few hundred
     lines. But the field's diff *grows* behind the barrier, so the "supports" condition fails. No
     `upstream-rattle` case is needed.
2. **The ghost heap (run in part)** (b38ad17, `docs/frontier/reviews/03/ghost_heap`). It is a `Store` of
   `u64` objects with `history: Vec<Seen<u64>>`, `slots: Vec<Option<u64>>` and the model `seen history`. The
   crate builds, in 161 lines. Unaided, the tactic proved that `drop_object` (emptying a slot, as a
   collector does) keeps `self.new ≡ self.old`, and proved `load`'s partial contract. `alloc`'s contracts
   took two list lemmas in the rule set, and the two invariants took about 40 lines by hand. Three plants
   are refused. An unproved binary pushing 10⁸ snapshots peaks at 1.9 MB, as one pushing 10³ does; 10⁷ words
   in a `Vec<u64>` peak at 78 MB. So a `Seen` history is a data witness that the model projects, at no
   cost at run time.
3. **The observation question (run)** (21c8a22). `spec.apply` was changed to intern for dispatch only and
   return the caller's store, with the code left as it was. Only `eval_ir-apply` fails: six generated goals,
   and the two answers `eval_ir-apply-returns-then-k-len-clause-unnamed-2` and
   `…-then-b-len-clause-unnamed-2` in `eval/proofs/Calls.antt` (`:45`, `:72`). `lower`'s and `cli`'s
   theorems pass. The ambiguity branch's exception carries text, not handles, so nothing dangles.

4. **Presence in the model (spike 2b, run)** (698defb, `docs/frontier/reviews/03/presence`). It is spike
   2's store with the model `record { objects = seen history; held = slots }`. `alloc` promises the new
   object held. `drop_object(h)` promises the objects unchanged, every other slot unchanged (a law with a
   side condition, `k ≢ h`), and `h` no longer present. `load(h)` requires `h` present and returns object
   `h`, so it is total. The crate builds, in 245 lines.
   - The tactic proved both clients unaided: `two_and_load` (two `alloc`s, then `load` of the first,
     `ensures result ≡ 1`) and `load_after_collect` (the same, with the second dropped first). It also
     proved `alloc`'s contracts and `load`'s result unaided. So a client proves nothing by hand. Presence
     after an `alloc` and across a collection of another object both come from the contracts.
   - By hand: spike 2's two invariants, `load`'s bound (a lemma, `held-bound`) and `drop_object`'s two new
     clauses. That is 43 proof lines more than spike 2.
   - Four plants are refused: a client loading the object it dropped (refused at `load`'s `requires`), a
     client dropping the object it then loads, `load` returning 0, and `drop_object` leaving the slot
     full.
   - *Not done:* objects that hold references, `collect` over roots with a worklist marker under
     `never_panics`, a serial → slot map, `store`, and validity on a real `eval_ir` contract. The last is
     the next experiment. On `main`, give the six cell functions in `reflect.rt` a `Store` with presence,
     and count what the run loop's invariant costs. **It refutes decision 1** if `collect` can't be proved
     total, or if validity can't be kept as one invariant of the run loop.

## Decide by

- **Now: the interface style and the setter rule.** `main` is setting the convention as this is written
  (#864, #910, #911 and ADR 0003, all of 2026-12-23). Each state record or lens added before the rule is
  one more to rewrite. The rule is forecast at no more than 5 proof lines on `main` (item 1; 7 with the
  tree evaluator's `State`), and it doesn't depend on the heap.
- **Decision 2, and decision 1's spec half: taken on `main`** by #740's mutable-struct layers, for struct
  instances. `Memory` and `Array` remain M8's.
- **Collection, when #27's collector is designed, before the first object is freed:** claim 3 as
  equality, presence in the store's model, validity.
  - Spike 2b shows that the client side is cheap.
  - Until then the code keeps every cell, and the spec's `unsupported` branch for a missing cell needs no
    validity.
  - If it waits, the collector reaches the cell functions through claim 3's weaker reading, at whatever
    size they have grown to: seven in `reflect.rt` at `1bde1a2` (the earlier count of six missed
    `run_builtin`).
  - Collection between top-level statements needs nothing from RFC 02. Collection inside calls waits for
    its machine.
- **Before `reval` covers user calls (RFC 04's item 8): `apply`'s interning.** Today it is one function's
  proof. Once `Agree` relates processes across a call, it is part of `Refine.antt`. This phase recommends
  keeping the interning, with reval's calls sharing `apply`'s dispatch.
  - RFC 04's research phase (`rfc/04` at `9c2c82f`) lists it as its Q7, owned here and due before its
    item 8. Item 8 is forecast at 950–1,750 lines, and comes after 04's items 1–4, RFC 02's item 3 (the
    fix for #664) and #795's split, before M10. So the decision isn't urgent, but nothing in it waits:
    item 4 can settle it now.
- **Before RFC 10's stage 3:** for engines that skip interning or intern in another order, `agrees` or
  dispatch on a list of argument types.

The draft gave one point, before M8's first layer, and justified it by proofs growing to "about 5×
today's". The research's 5× is a hypothetical size of the *specs* (`proofeng.md:181`), not a forecast of
the proofs.

## Open questions

- Is completeness of collection a proved claim or a tested one? (Whether `OutOfMemoryError` is an outcome
  is answered: it stays "may abort", SPEC.md:62-63.)
- Is validity a ghost field of `Machine`, proved after each write, or explicit clauses on the
  heap-touching functions only? The build phase should try the ghost field first. This phase adds one
  forecast: under lenses, an action zoomed away from the heap and the roots needs no preservation lemma
  (The heap, "The collector").
- Does `Cell` move into the `heap` crate, or is the store generic in its object, given a function that
  lists an object's children? This phase infers the first, and the build phase decides.
- Should facts' `compose` be `abbrev`? facts' own rule says a lens that a spec computes through is an
  `abbrev` (`facts/README.md:185`), but a composite can't be computed through while `compose` is plain
  `pub` (`Lens.antt:24`). That is facts' question, not this RFC's. Until it is answered, write each part
  of a part as its own lens.
- (Answered in this phase.) The interface style: lenses and zooms written with update syntax, with laws
  as lemmas (Interfaces).
- (Answered by `main`.) The draft asked whether the tree evaluator could stay heap-free. It can't: its
  `State` gained `heap` in #821, because process operations read and write cells. RFC 04 should take that
  as given.
- Do closures arrive before or after M8? They decide how soon the allocate-in-step rule is tested, and
  where `Core.Box` is decided.
- (Answered.) The draft asked whether a shut spec is acceptable for review, and whether the rule should
  override the skill's "write `abbrev pub`". Under the revised rule nothing is shut until a spec
  representation changes, and the setters stay `abbrev pub`.

## Related proposals

- **RFC 02, the machine:** frames as data in the spec, which makes roots a spec function and safe points
  the head of one loop. Today `run_callee` keeps the caller's frame on Rattle's stack, where no marker can
  find it. *Forecast:* the same `Seen` history would let the trace stream. The code would write each event
  out and keep only its snapshot, where `Process.trace` now holds every event in memory.
  - From this phase, for RFC 02's own text:
    - **Roots:** a function `roots : State → List Value` over the globals and every frame's slots and
      statement values, the running one's and each caller's (`Suspended.frame`).
    - **Events carry bytes:** RFC 02's own rule. It matters for roots only once a session runs on after
      an uncaught error (M11). Today the run stops at the first, so the trace holds no root.
    - **Update syntax** for the setters of `State` and `Suspended` from the start.
    - **A `state_machine` lens,** so that "a step leaves the callers as they were" is `keeps-zoom`.
    - **`s_apply`, RFC 02's copy of `apply`** (`rfc/02`'s `eval/specs/EvalIr.antt:570`), follows
      whichever interning side lands. Keeping the interning, as recommended here, needs no change.
- **RFC 04, reference semantics and coverage:** its draft named `eval_ir` with the heap as *the* semantics,
  and kept the tree evaluator a heap-free M4 theorem. On `main` the tree evaluator's `State` already holds
  the heap (#821). RFC 04's research phase (`rfc/04` at `9c2c82f`) takes that as given. Its ADR 0008
  (proposed) makes `specs.run_program` the reference, and freezes the tree evaluator at M4's forms,
  "frozen in the forms it runs, not free of a heap". Decision 4 is its Q7, due before its item 8.
  This phase recommends keeping the interning. reval's user calls should then go through a dispatch
  function shared with `apply`, as all three evaluators already share `run_builtin_at` (#906).
- **RFC 08, fidelity charter:** which outputs must match Julia exactly, and which up to a normalisation
  (addresses, `objectid`-driven order). It should also list `objectid` reuse, `Base.summarysize` (layout
  sizes) and allocation statistics as outside fidelity. Its type-hash rule (Profile on 1.14, with
  `build_id` for modules made at run time; Exact from 1.15) is cited under Smaller rules.
- **RFC 09, foreign surface and text:** hashes of strings and symbols that decide printed `Dict` order.
- **RFC 10, performance runway:** caches and backends below the spec. #352 interns the tuple and stays
  equal. `agrees` is only for engines that skip interning or intern in another order (stage 3 on).
  Since process actions are zooms, a `Machine` fuel field costs no lemma per action, by `keeps-zoom`.
- **The index** (`docs/frontier/README.md`) needs a change, not made here. Its entry (`:50-52`) says
  SPEC.md's claim "pushes the collector into every proof" and that "each new field ripples through the
  lowering proofs". After the review, the first should read "into each heap-touching implementation
  contract", and the second was measured false for `Process`. Its table (`:78`) gives the cost if late as
  "the collector in every evaluator theorem; per-field ripples at 5× the size", and the cost now as "laws
  modules"; both need the same correction ("lenses and update syntax", after this phase). The decide-by
  table (`:107`) should split RFC 03 as above.

## Would become

Amendments to SPEC.md's heap claims, drafted below: claim 3 as equality on the model, presence and
validity, roots, and safe points. Left to #27's design, and not drafted here: `Memory` as a primitive
(M8), a `Seen` history, `ids` as a parameter, and `reval`'s allocation rule (Observation levels), with
boxing decided in scope resolution. A small T2 issue for the setter rule (record
update syntax, the `Machine` rebuilt in `Calls.antt` and `state0` moved out of `Refine.antt`; the tree
evaluator's `State` and `Front.antt`'s `s0` stay, under ADR 0008). A decision
on `apply`'s interning, with RFC 04. The validity experiment on `main`'s cell functions before #27's
collector. No `upstream-rattle` case. The two Rattle asks under Interfaces are written there, not filed.

**The sentence for `AGENTS.md`** (the "Rules" list; drafted in this phase, item 5):

> - In AnTT, a state record is built from nothing only where a new one starts (a run's start, a callee's
>   first frame), in the file that defines it. Any other value of it is an update, `record p { f = x }`
>   with `p` a variable or a field of one, and a lens's `set` is written the same way. Then a new field
>   changes no setter, and a proof only where it rebuilds a record from its fields. An action on one part
>   of the state is a `zoom` through that part's lens (facts' `Lens`). Write a definition in its idiomatic
>   form. Where the prover forces another shape (#910, #911), give it a body that computes to native
>   operations and record literals, and keep the idiomatic form as a lemma beside it.

What each sentence rests on:
- **"Built from nothing … rebuilds a record from its fields":** spike 1 measured the setters (`fda7025`,
  `0c457c9`, at `7f00e9a`). An update of a variable elaborates to the literal, up to unfolding a
  projection function (`primer-language.md:254`; `antt-refiner/src/record.rs:673-679`). `Parse.antt` has
  42 record updates already.
  - The fresh records on `main` are the `start`s and `call_entry`'s frame (`EvalIr.antt:182`).
  - `callee-runs` is the one proof that rebuilds a `Machine` from its fields (item 1).
  - The sentence is about AnTT. The code's struct literals change with a new field whatever the spec
    does (`process.rt:148`, `eval_ir.rt:347`, `:554`).
  - Item 1 measures the rule on `main`. *Forecast at `1bde1a2`.*
- **"An action on one part … `zoom`":** `main`'s 6 lenses and 10 zooms, which prove (Evidence, at
  `1bde1a2`), and #864's convention.
- **"Write a definition in its idiomatic form …":** #864's working rule, which makes the idiomatic form
  the default and keeps "the idiomatic equation as a lemma" only where the prover forces another shape.
  #910's and #911's workarounds are that exception, measured by their authors on `main` (`emit-tell`,
  `steps-foldM`).

**The text for `docs/SPEC.md:198-205`** (drafted in this phase; item 5 ties each sentence to its commit
after the build phase):

> ### Heap and garbage collection
>
> Mutable values live in an object store that the interpreter owns, and a value refers to one by handle.
> Immutable values (numbers, tuples, symbols and instances of immutable structs) are values, never
> objects. The spec models the store as the sequence of every object ever allocated, indexed by handle:
> allocation appends, and no handle is reused. The spec never collects. The implementation's store also
> knows which objects it still holds, and the spec doesn't see that.
>
> - The roots are Main's globals and the value of the last top-level statement. Every handle reachable
>   from them names an object that the store still holds.
> - Reads and writes act on the model as sequence lookup and update. A read of an object that the store
>   no longer holds is refused by its precondition, never answered.
> - A collection never changes the model, and every object reachable from the roots stays held. It runs
>   only where every live value is in a root: between top-level statements.
> - Collection is not observable in Verne: `WeakRef` and finalizers aren't supported, and `objectid` and
>   allocation statistics are outside fidelity. In Julia they do make it observable.

When RFC 02's machine lands, the roots add every frame's slots and statement values, the running one's
and each caller's, and collection may also run at the head of the machine's loop. The text describes
`main` as it stands when it lands, not a machine still in review.

What each part rests on:
- **The sequence model, appending, and no reuse:** true of `main`'s spec by definition: `heap : List
  Cell`, and `alloc` appends (`Process.antt:90`, `:107-109`), since #818. *Read.*
- **Presence in the store, hidden from the spec:** spike 2b (`698defb`), and the Proposal's heap section.
- **Immutables are values:** true of `main` by definition. Immutable instances are `instance` values, and
  only mutables are `ref`s (`base/specs/Lib.antt:43-50`, #820). Strings aren't values on `main` yet
  (#744), so the text doesn't name them. *Read.*
- **The roots:** Main's globals and `last` at `1bde1a2` (`lower/src/run.rt:209`, `:223`, `:232`). The
  trace adds none, since a run stops at its first `uncaught` event (`:183-186`). A session that runs on
  after an error (M11) would make those events' values roots, unless RFC 02's "events carry bytes" lands
  first. *Read.*
- **Validity, and a refused read:** spike 2b on a toy store, where a load of a dropped object is refused.
  On `main` it is item 3. *Forecast.*
- **A collection never changes the model:** spike 2 on a toy store (`b38ad17`, `drop_object` keeps
  `self.new ≡ self.old`). A collector over roots is item 2. *Forecast.*
- **Where it runs:** between statements, item 3 *(inferred)*.
- **Not observable in Verne:** a design choice. `probe.jl` on 1.14.0-rc1 shows that Julia's collection is
  observable (a dead `WeakRef` reads `nothing`, finalizers run, ids are reused), which is why those stay
  unsupported (RFC 08).

## Follow-up work

The RFC is complete when the setter rule is measured on `main`'s state records, a collector over roots is
proved against a store with presence, validity is measured on `main`'s cell functions, and both sides of
decision 4 are built, so that decisions 1, 3 and 4 rest on measurements.

1. [ ] **Rewrite `main`'s state setters with record update syntax, and remeasure a new field.** On `main` at
   `4b500b9`, `eval/specs/Process.antt` has seven setters that list every field, `heap` included: `set_dh`,
   `alloc`, `set_defs`, `set_globals`, `emit`, `emit_all` and `with_bodies`. Rewrite them as `record p { f = x }`,
   adapting `docs/frontier/reviews/03/update_syntax.py`, then add a field with no meaning (as `dummy_field.py`
   does), count its lines, and revert it. Then apply the rule to the other state records: `Defs`
   (`with_store` and `declare_defs` in `eval/specs/Define.antt`), `Machine` and `Frame` (the setters in
   `eval/specs/EvalIr.antt:58-79`, and the `Machine` built by hand at `eval/proofs/Calls.antt:107-109`),
   `RState` (`lower/specs/Reval.antt:65-68`, and `state0` at `lower/proofs/Refine.antt:5194`), and the tree
   evaluator's `State` (`eval/specs/Eval.antt:69-81`, and `s0` at `lower/proofs/Front.antt:2199`).
   - Starts from: `fda7025` and `0c457c9` show the change on `7f00e9a`'s five setters. Don't cherry-pick them:
     `main`'s `Process.antt` has `heap` and two more setters. Rerun the adapted script.
   - Forecast: on `7f00e9a` the rewrite needed no proof edit, and the field then cost 8 lines added and 3
     removed, in 3 files (Experiment, spike 1). For the other records, no proof edit **[inferred]**. Two or
     three builds of `eval`, `lower` and `cli` (26 s warm, 715 s cold in review).
   - **At `1bde1a2` (research phase, read; Evidence, "Record literals by record"):**
     - **What moves.** `Process`: 8 literals to update syntax, `start` aside, counting `process_trace`'s
       `set`. `Defs`: 4, written in place as `record defs { … }` in `Define.antt:53`, `:60`, `:67` and
       `EvalIr.antt:378`; `start_defs` stays. `Machine`: 5, with `Frame` nested in 2 of them; `entry`
       stays. `RState`: 2.
     - **The tree evaluator's `State` stays as it is.** ADR 0008 (proposed, `rfc/04` at `9c2c82f`) freezes
       the tree evaluator at M4's forms, so no form will add a field to it. Its 5 setters, `state_trace`'s
       `set` (`Eval.antt:82`), `run`'s inline start (`Eval.antt:373`) and `s0` stay unless a change of the
       process reaches them. That keeps `Front.antt` (2,097 lines at `1bde1a2`, the home of `program-lowers`) out of item 1.
       Including it would add the 5 rewrites and `s0`'s 2 proof lines.
     - **Lenses.** `process_trace`'s `set` (`Process.antt:170`) becomes `record p { trace = t }`. No new
       lens is needed for this item.
     - **Proof lines, forecast at no more than 5.**
       - `callee-runs` (`eval/proofs/Calls.antt:107`, `:109`) rebuilds a `Machine` from its three fields:
         up to 3 lines.
       - `state0` (`lower/proofs/Refine.antt:4917-4918`) moves to `Reval.antt` as reval's start: 2 lines.
       - `s0` (`lower/proofs/Front.antt:2077-2078`) stays, with the tree evaluator's `State`.
     - **No other proof edit is expected.** An update of a variable elaborates to the literal, up to
       unfolding a projection function, and the setters keep their names, so rule heads don't move. Every
       setter updates a variable. An update of a compound term would become a `let`, and the rule doesn't
       allow it.
       - A new `Machine` field that a call sets (RFC 02's, or RFC 10's fuel) may still add a hypothesis
         to `callee-runs`, because the code builds the callee's machine field by field (`eval_ir.rt:554`).
     - **The new field's cost:** forecast 8+/3−, as at `7f00e9a`. That is the record and `start` in
       `Process.antt`; the struct, its `impl Model` literal and `start` in `process.rt`; and
       `empty_process` (`eval_ir.rt:346-354`).
     - **Builds:** two or three, unchanged. Stop and report if the proof edits pass about 50 lines; the
       forecast is far below that.
   - **Done when:** `bazel build` of `//crates/verne/eval`, `//crates/verne/lower` and `//crates/verne/cli`
     proves with every setter of those records written by update syntax; a plant (a setter that sets the new
     field to 0) is refused; and the RFC states the proof lines edited and the field's cost on `main`.
2. [ ] **Build the heap store with a collector over roots, in a new crate.** Grow spike 2b
   (`docs/frontier/reviews/03/presence`) into `heap`: objects shaped like `pr.Cell`, whose fields are `Value`s
   that may hold `ref` handles; `alloc`; a total `load`; `store`, which replaces the object's snapshot in the
   history; `reachable objects roots` as a spec function; and `collect(roots)` with a worklist marker under
   `never_panics`. `collect` ensures `objects.new ≡ objects.old`, `present.new ⊆ present.old` and
   `reachable objects roots ⊆ present.new` (Proposal, "The heap"). Slots are reached through a serial → slot
   map whose empty parts are dropped; if that costs more than the rest of the store, keep spike 2b's flat
   slots and state the leak (one word per allocation ever made). Completeness (unreachable objects are freed)
   is a test, not a proof. Values nest, so the marker walks values from the same worklist or under a depth
   bound **[inferred]**. A crate of its own, because `eval` is already 13,694 lines of code, specs and proofs
   against the 10,000-line budget **[inferred]**.
   - Starts from: spike 2b, `698defb`, whose package comes over with `reviews/03/`. Nothing to cherry-pick.
   - Forecast: the RFC gives none. Spike 2 took 161 lines and spike 2b 245, of which 43 proof lines were new.
     With references, `store`, the slot map and the marker: 400–700 lines and 4–8 builds **[inferred]**.
   - **At `1bde1a2` (research phase, a design only; Proposal, "The collector"):**
     - The interface is the crate's Rattle contracts. The spec adds only `Reach` and lemmas. `Process.heap`
       stays a `List Cell`, reached through `process_dh`, and each cell through `list-indexed`'s parts.
     - `Cell` moves into `heap` *(inferred)*.
     - `eval` is 14,120 lines of `.rt` and `.antt` at `1bde1a2` (14,136 at `4b500b9`, by the same count),
       so a crate of its own still holds.
     - Forecast unchanged: 400–700 lines and 4–8 builds **[inferred]**. Nothing here waits for RFC 02.
   - **Done when:** `bazel build //crates/verne/heap` proves every contract, with a planted bug refused for
     each new claim (a `collect` that frees a reachable object, one that changes the history, a marker that
     skips a child, a `store` that keeps the old snapshot); its `rattle_test` shows an unreachable cycle
     freed; and the RFC states the lines by hand and by the tactic.
3. [ ] **Run the validity experiment on `main`'s cell functions.** Replace `Process`'s `heap: Vec<Cell>`
   (`eval/src/process.rt:126`) with item 2's store, whose model gives the spec only `objects`, so
   `Process.antt`'s `heap : List Cell` stays as it is. The six functions in `eval/src/reflect.rt` that read or
   write cells (`cell_field`, `getprop`, `setprop`, `call_process`, `materialize`, `materialize_all`), and
   `new_cell` (`eval/src/eval_ir.rt:786`), go through it; so does the tree evaluator's `State.heap`
   (`eval/src/eval.rt:44`), which calls `call_process` and `materialize_all`. Make validity (every handle
   reachable from the roots is present) a ghost field of `Machine` first, as the open question asks, with one
   preservation lemma per operation that writes the heap. Count what the run loop's invariant costs. Callers'
   frames are on Rattle's stack, so no collection runs inside a call; call `collect` only between top-level
   statements (`run_stmts`, `lower/src/run.rt:204`), where only Main's globals hold refs **[inferred]**.
   - Starts from: nothing on the branch. At `4b500b9` the six functions are still the only ones in
     `reflect.rt` that touch cells (`:388-640`).
   - Forecast: the RFC names the contracts that would carry validity (the six functions and the run loop's
     invariant), with no line count. 300–800 lines and 5–10 builds of `eval`, with `lower` and `cli` rebuilt
     each time **[inferred]**.
   - **At `1bde1a2` (research phase, read):**
     - **The code functions** that touch cells are seven in `reflect.rt`: `cell_field` `:390`, `getprop`
       `:402`, `setprop` `:483`, `call_process` `:514`, `run_builtin` `:537`, `materialize` `:581` and
       `materialize_all` `:616`. The earlier count of six missed `run_builtin`, which read `p.heap` for
       `print` at `4b500b9` too (`reflect.rt:535-545`). Add `new_cell` (`eval_ir.rt:787`), and the tree
       evaluator's `State.heap` (`eval.rt:47`) with its `named_call` (`:358`). `Process.heap` is still
       `process.rt:126`.
     - **In the spec,** the heap is reached only through `run_builtin_at`'s lens (`Reflect.antt:309-315`)
       and `alloc` (`Process.antt:107-109`).
     - **Under lenses,** the preservation lemmas are forecast at five: `new_cell`, `setprop` (once, for
       all three evaluators), `put_slot`, `put_value` and the store to a global. Actions zoomed into the
       definitions need none, once they go through a `machine_defs` lens. That lens is written as an
       `abbrev` record (facts' `compose` is plain `pub`), and the zooms are forecast to need no proof
       edit, since they compute to the same terms *(inferred)*.
     - **The roots between statements** are Main's globals and `last`, the previous statement's value
       (`run.rt:209`, `:223`, `:232`), which the item's "only Main's globals" missed. The trace holds no
       `uncaught` event between statements, since the run stops at one (`run.rt:183-186`).
     - **The tree evaluator's heap** stays under ADR 0008: RFC 04 calls the tree evaluator "frozen in the
       forms it runs, not free of a heap". Nothing runs `collect` on it, so its store needs no roots. Its
       invariant can be that nothing was ever collected, which gives every load its `present h`. It
       changes only because it shares `call_process` and `materialize_all` with `eval_ir`, and
       `Front.antt` should stay unedited, as the done-when asks *(inferred)*.
     - **Forecast unchanged:** 300–800 lines and 5–10 builds **[inferred]**. Collection between statements
       doesn't wait for RFC 02. Collection inside calls does.
   - **Done when:** `eval`, `lower` and `cli` prove with the store in place; `lower/proofs/Refine.antt` and
     `lower/proofs/Front.antt` are not edited; a planted bug is refused for each new claim (a cell function
     reading a freed object, a write that breaks validity, a `collect` given too few roots); all conformance
     programs print the same; and the RFC states the lines taken by the run loop's invariant and by each
     preservation lemma.
4. [ ] **Build the other side of decision 4: an `apply` that returns the caller's store.** Spike 3 changed only
   the spec, and `eval_ir-apply` failed by design (six goals, and two answers in `eval/proofs/Calls.antt`).
   Finish it on `main`: the code interns the call tuple into a scratch store for dispatch and returns the
   caller's store (`eval/specs/EvalIr.antt:208-231`, `eval/src/eval_ir.rt:458`), and the proof is repaired.
   - Starts from: `21c8a22` (`spike: RFC 03 review, spec.apply keeps the caller's store (fails by design)`)
     shows the spec change on `7f00e9a`. Reapply it by hand.
   - Forecast: the RFC says it "costs `apply`'s implementation a scratch store", with no count. Under 150
     lines and 2–3 builds of `eval` **[inferred]**.
   - **At `1bde1a2` (research phase, read; Proposal, "Observation levels"):**
     - **Recommended: keep the interning.** Build this side anyway, so that both sides are measured. Keep
       "keep interning" on the branch, and this side in a named commit.
     - `apply` is `EvalIr.antt:217-244` (it interns at `:221-222`, and the ambiguity branch at `:241`).
       The code's `apply` is `eval_ir.rt:459`, and spike 3's answers are still `Calls.antt:45` and `:72`.
       Its shape hasn't changed since `7f00e9a`, so the forecast stands: under 150 lines and 2–3 builds
       **[inferred]**.
     - `s_apply`, `rfc/02`'s copy of `apply` (`eval/specs/EvalIr.antt:570`), interns as `apply` does and
       follows whichever side lands.
     - **Due before RFC 04's item 8** (its Q7, `rfc/04` at `9c2c82f`). Item 8 waits for 04's items 1–4,
       RFC 02's item 3 and #795's split, so this item has time, and needs nothing from them.
   - **Done when:** `bazel build //crates/verne/eval` proves the variant with a plant refused, `lower` and
     `cli` pass with no edit, and the RFC states its cost beside "keep interning" and records the choice made.
5. [ ] **Write the amendments.** In the RFC, give the replacement text for `docs/SPEC.md:198-205` word for word
   (claim 3 as equality; presence; validity; roots; safe points) and the setter rule's sentence for
   `AGENTS.md`, each tied to the item and commit that supports it. `docs/SPEC.md` and `AGENTS.md` themselves
   stay unchanged on the branch, since the heap claims land with #27's design **[inferred]**.
   - Starts from: nothing.
   - Forecast: RFC text only.
   - **At `1bde1a2` (research phase):** both texts are drafted in Would become, each part tied to the
     evidence it rests on and marked measured or forecast. Tying them to commits waits for items 1–4.
   - **Done when:** the RFC's Proposal and Would become quote the exact text, and each sentence names its
     evidence.

**Depends on:** nothing has to land first. Items 2 and 3 work on `main`'s heap as #740 left it at `4b500b9`; if
#740's later layers add functions that touch cells before the session starts, they join item 3. Collection
inside a call needs RFC 02's frames as data (roots as a spec function), which item 3 doesn't attempt.

**What waits for RFC 02** (re-read at `1bde1a2` and `rfc/02` at `33601eb`):
- Collection inside calls, and the roots as a function of its `State`.
- `s_apply`, its copy of `apply`, which follows item 4.
- RFC 02's rule that events carry bytes matters for roots only once a session runs on after an uncaught
  error (M11). Today the run stops at the first.

Items 1, 2 and 4, and item 3 with collection between statements only, wait for nothing.

**Touches:**
- `eval/specs/Process.antt`, `eval/specs/Define.antt`, `eval/specs/EvalIr.antt` (setters; item 4's `apply`),
  `eval/specs/Eval.antt`, `lower/specs/Reval.antt` (item 1);
- `eval/proofs/Calls.antt` (the hand-built `Machine`; item 4's `eval_ir-apply` answers),
  `lower/proofs/Refine.antt:4917-4918` and `lower/proofs/Front.antt:2077-2078` at `1bde1a2` (only their
  hand-built start records);
- `eval/src/process.rt`, `eval/src/eval_ir.rt` (item 1's field, reverted; item 3's store, `new_cell` and the
  ghost field; item 4's `apply`), `eval/src/reflect.rt`, `eval/src/eval.rt`, `eval/BUILD.bazel`, and a new proof
  file in `eval/proofs/` for validity **[inferred]**;
- `lower/src/run.rt` and its proof file, for `collect` between statements **[inferred]**;
- a new crate `heap` (`src/lib.rt`, `specs/Heap.antt`, `proofs/`, `BUILD.bazel`, `README.md`), and its row in
  `crates/README.md`;
- `docs/frontier/reviews/03/` (the adapted scripts) and this RFC.

## Review: claims checked

Checked against `7f00e9a` and Julia 1.14.0-rc1 (juliaup's `+1.14.0-rc1` channel). Line numbers are the
draft's where it gave them. Julia snippets are in `docs/frontier/reviews/03/probe.jl`.

| Claim (draft) | Finding | Evidence |
|---|---|---|
| Every `eval_ir` function's contract says its result and new `Machine` equal a spec function's | Partly: true of the 21 that take `&mut Machine`; the rest state `result ≡ …` | `eval/src/eval_ir.rt`: 68 `ensures`, 21 of the form `m.new ≡`, e.g. `:313-315`, `:520-521` |
| All state that outlives a statement is in `Process`, shared by `eval_ir`, `reval`, the CLI and the lowering proofs | Confirmed; the frame and the world are in `Machine` | `Process.antt:71-77`; `Reval.antt`'s `RState` holds `locals` and `process`; `cli/specs/Lib.antt:37` |
| Every Julia value is an immutable tree; there is no heap | Confirmed | `base/specs/Lib.antt`: `Value` has no handle constructor; no `crates/heap` |
| SPEC.md's quoted heap claims | Confirmed (text) | `docs/SPEC.md:198-205` |
| Claim 3 makes collection a change of the model | Partly: it *permits* a changed model; the RFC's design meets claim 3 as written | `docs/SPEC.md:205`; equality implies "unchanged on the reachable part" |
| Under claim 3, the relation is carried through 5,078 lines of `Refine.antt` | Wrong: `Agree` relates two spec states and no spec collects; the relation would land on `eval_ir.rt`'s heap-touching contracts | `Refine.antt:100-103` (`Machine` and `rv.RState` are spec records); in spike 3, `lower` doesn't see `apply`'s store at all |
| `call`'s contract at `eval_ir.rt:313-315` | Confirmed | as quoted |
| `Agree` at `Refine.antt:100-103` begins with process equality; `Refine.antt` is 5,078 lines | Confirmed | `git show 7f00e9a:crates/verne/lower/proofs/Refine.antt \| wc -l` gives 5078 |
| `Matches` is in `Refine.antt` (the brief) | Wrong file | `lower/proofs/Front.antt:74` |
| Adding `bodies` (bd629e2) changed 17 files; 087f6c5 changed 21, including `Refine.antt` and `Front.antt` | Partly: the counts are right, the attribution isn't | bd629e2 changed `bodies`' *type* to `Option` (4 proof files, about 147 lines); `bodies` came in 8b4e31f (29 files). 087f6c5: 5 proof files, about 145 lines, no new state. No proof edit touches a hand-built `Process` |
| Each widening rippled through the proofs because there are no barriers | Wrong (measured) | a field with no meaning costs no proof line (a1257a8); the past proof edits follow the fields' meaning |
| seL4: a cross-cutting feature cost 17–32% of the original proof effort | Not rechecked | proofeng report (literature) |
| 1,758 `abbrev pub`, 77 `unfoldable pub`, 6 plain `pub`, "though AnTT shuts definitions by default" | Partly: the counts are right, but the 6 plain `pub` are lemmas, so no definition is shut | pattern `^ *abbrev pub ` etc. over 70 files; also 14 private `abbrev`; `eval/specs/Monad.antt:44-80` |
| `find :82`, `assign :116`, `define_const :122`, `set_defs :127`, `set_globals :130`, `emit :133` are `abbrev` | Confirmed | `eval/specs/Process.antt` at those lines |
| Proofs unfold records directly, and a new field touches every place one is built | Wrong for `Process`: it is built only by `start` and five setters in `Process.antt`, and in two places in code | `Process.antt:80-142`; `process.rt:132`; `eval_ir.rt:349`; a1257a8 |
| `Front.antt`, `Eval.antt` and `EvalIr.antt` build some (`Process`) records by hand | Wrong: they build `State` (`Eval.antt:67-79`, `:359`; `Front.antt:2198`) and `Machine`/`Frame` (`EvalIr.antt:58-79`). The one `Machine` built outside its own file is at `Calls.antt:107-109` | `git grep 'record {'` over the specs and proofs |
| Opacity left 249 goals (`PITFALLS.md:89-91`) | Confirmed; there it was a quantified predicate whose rules have side conditions | `docs/PITFALLS.md:89-92` |
| Laws modules (projection laws) fare better than `keeps` | Confirmed for projection laws (spike 1); untested for laws with side conditions | 63d6fb9: four `set_globals` laws close three `eval_ir` contracts and one `reval` contract through the rule set |
| `apply` observes interning (`EvalIr.antt:207-216`) | Confirmed (`:207-212`); only `apply`'s own proof depends on it | spike 3 (21c8a22): 6 goals and 2 answers in `Calls.antt`; nothing in `lower` or `cli` |
| A cache hit that skips interning is not equal to the spec, though no program can tell | Confirmed. #352 as planned interns, so it is unaffected. A skipped interning shifts the type handles inside later `typ` values | #352's text; `base/specs/Lib.antt:37` (`typ : ℕ → List ℕ → Value`) |
| `call_full` has 5 call sites outside its definition | Partly: `git grep` finds 6 lines outside `Builtins.antt:846-847`, three of them prose. The real uses are `Eval.antt:241`, `Reflect.antt:70` and `builtins::call`'s contract (`builtins.rt:1725`), which 4 places call | `git grep -n call_full 7f00e9a` |
| Builtins should take a read-only heap view now: `call_full heap n vs` | Mostly done already: `run_builtin n vs p` takes the whole process since 087f6c5 | `Reflect.antt:67-70` |
| The type store is append-only and its lemmas use that; "a collected heap isn't prefix-monotone" | Partly: confirmed, but the reason is mutation, not collection | `types/lemmas/Stable.antt:88`, `:202`; `types/lemmas/Merge.antt:27` |
| `v = Any[]; push!(v, v); println(v)` prints a circular reference | Confirmed | `Any[Any[#= circular reference @-1 =#]]` |
| An 800-element tuple read costs about 11 ns per element | Not rechecked | perf report |
| `objectid` of a mutable is `inthash(address)` and differs between processes, as does `Dict` order with mutable keys | Confirmed | `src/builtins.c:573` at `v1.14.0-rc1`: `return inthash((uintptr_t)v);`. `Dict(M(i) => i for i in 1:5)` printed three different orders in three runs |
| (Implied) WeakRef and finalizers are the only ways a program observes collection | Partly: the ids of dead objects are also reused | 200,000 `M(i)`, `GC.gc(false)` every 1,000: 193,052 and 193,195 reused ids; a dead `WeakRef` reads `nothing`; the finalizer ran once |
| `===` is handle equality for mutables and structural for immutables | Confirmed | `I(1, a) === I(1, a)` is `true`, `I(1, a) === I(1, b)` is `false` for distinct `a`, `b`; `objectid(a) == objectid(b)` is `false` |
| `Array` is a mutable struct over a `Memory`, as upstream builds it | Confirmed | `base/boot.jl:82-84` at `v1.14.0-rc1` (comments: `ref::MemoryRef{T}`, `size::NTuple{N,Int}`) |
| A flat `Vec` indexed by serial would leak about 8 bytes per allocation ever made | Confirmed (arithmetic) | one word (slot index or pointer) per serial |
| The `Store` keeps a **ghost** copy that the model projects; spike 2 asks if a `ghost` field can carry a *data* witness | Wrong as stated: a ghost field is a proposition. A `Seen<T>` field can carry it | `statements/README.md:390`; `REFERENCE.md:262-270`, `:286`; spike 2 (b38ad17) |
| `collect` ensures `store.new ≡ store.old` and `reachable ⊆ present(store.new)` | Partly: `present` can't be read off a model that is only the history. Presence has to be in the store's model, projected out of the spec's | spike 2: `load` gets only a partial contract; heap research R5 (`heap.md:149-153`) |
| Collection only at the loop head makes "every handle in a live value is present" one loop invariant | Partly: each heap operation also needs a preservation lemma, and the loop head isn't a root set until RFC 02 | `eval_ir.rt` `run_callee` keeps the caller's frame on the native stack |
| `Core.Box` and lowering temporaries for splatting or destructuring could break allocate-in-step | Partly: the temporaries are tuples, which are values; only `Core.Box` is a mutable | decision 2 keeps immutables off the heap |
| The Rattle skill says to write `abbrev pub` | Confirmed; its `references/large.md:11` also advises `unfoldable` for large definitions | the `rattle` skill's `SKILL.md` and `references/large.md` |
| The research forecasts proofs at about 5× today's size | Wrong: the 5× is a hypothetical size of the specs | `proofeng.md:181`: "15k lines of verne specs today … At 5x, …" |
| `OutOfMemoryError`: an outcome, or "may abort"? (open question) | Answered: "may abort" | `docs/SPEC.md:62-63` |
| (Review) a new `Process` field costs no proof edit | Confirmed again on `main` | #818 added `heap`: 4 files, 37+/11−, no proof file |
| A heap makes array builtins need more of the state | Confirmed on `main` | #821: `call_process` takes the definitions and the heap together |
| The tree evaluator can stay heap-free (open question) | Wrong on `main` | #821: `State` gains `heap`; `Front.antt`'s `Matches` gains a conjunct (17 lines) |
| The spec heap only grows, and `===` is handle equality for mutables | Confirmed on `main` | `Process.antt:93-95` (`alloc` appends; nothing frees); `base/specs/Lib.antt:89` |
| With presence in the model, a client of two `alloc`s and a `load` needs proofs by hand | Wrong (measured) | spike 2b (698defb): both clients proved by the tactic; a load of a dropped object refused |
| Spike 1's rebuild times differ between the variants | Not seen | `timing.out`: 14.7–16.0 s base, 15.0–16.0 s barrier, 16.9–22.9 s update syntax, load 12 to 20 |
| Step counts before and after the barrier (spike 1) | Not available | Rattle's Bazel rules report none; the records hold only the step limit |

### Rechecked in the research phase (`main` at `1bde1a2`, read only)

| Claim | Finding | Evidence |
|---|---|---|
| `Process` record literals went from 6 to 8 to 9 | Confirmed | `7f00e9a`: 6; `4b500b9`: 8 (adds `set_dh`, `alloc`); `1bde1a2`: 9 (adds `process_trace`'s `set`, `Process.antt:170`) |
| `Process` is built only in `Process.antt` | Confirmed for the specs; the code builds it at `process.rt:148` and in `empty_process` (`eval_ir.rt:346-354`) | brace-matching count, checked by `git grep` |
| The other state records are built only in their own files | Wrong for `Defs` (4 literals in `Define.antt` and `EvalIr.antt:378`) and for three start records in proofs | Evidence, "Record literals by record" |
| Record update syntax elaborates to the full literal | Confirmed for an update of a variable or a projection of one, up to unfolding the projection function; any other updated term becomes a `let` | `antt/docs/primer-language.md:254`; `antt-refiner/src/record.rs:673-687`, `:134-142` at Rattle `3237c1496`; 42 record updates in `syntax/specs/Parse.antt` |
| The tactic can't compute through a lens's projections (#910's title) | Partly: it computes through `abbrev` lens records in 10 zooms and `refl` lemmas. #910's repro also goes through `list-semigroup`, an `instance` not marked `abbrev`, which AnTT keeps abstract by design | `eval/proofs/EvalIr.antt:67-71`; `RevalLen.antt:55`, `:243`; `Zoo.antt:141`; `primer-language.md:194` |
| `emit-tell`, `raised-tell` serve the proofs | No: nothing uses them, nor the trace lenses beyond them | `git grep` at `1bde1a2` |
| `grind` hits its depth limit through a `MonadCore` record (#911) | As reported; not re-run | #911; `steps-foldM` in `lower/specs/Run.antt` |
| ADR 0003 addresses lenses or tactic gaps | No: it names `#[test]`, lemma libraries and std, and sends tactic gaps upstream | `adr/0003-build-our-own-surface/README.md` |
| facts' `compose` can be computed through | No: it is plain `pub` | `crates/rattle/facts/lemmas/Lens.antt:24` |
| `call_full` has two spec callers | Now one | `Reflect.antt:313`; `builtins.rt:1766` is the code's contract |
| `apply` interns into the caller's store (`EvalIr.antt:207-212`) | Confirmed, now `:217-244` | `:221-222`, `:241`; spike 3's answers still `Calls.antt:45`, `:72` |
| Six code functions in `reflect.rt` touch cells | Seven: the count of six missed `run_builtin`, which read `p.heap` at `4b500b9` too (`:535-545`) | `reflect.rt:390-616` |
| `state0` at `Refine.antt:5194`, `s0` at `Front.antt:2199` | Moved | `Refine.antt:4917-4918`, `Front.antt:2077-2078` |
