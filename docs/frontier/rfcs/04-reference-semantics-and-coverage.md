# RFC 04: One reference semantics, and refinement that keeps up with the language

> **Verdict: revise.** 2026-12-23, Opus review of `7f00e9a` (`main` checked up to `a2da323`).
> - **The gap is larger than the draft said.** `lower-refines` is stated over `eval_ir` without method
>   bodies, but `run_program` runs a program's first definition and every statement after it by
>   `eval_ir_in` (`has_def` is true for `abstract type` and `struct` too). So no theorem covers a
>   statement from a program's first definition on. Today 24 of the 70 programs in
>   `tests/conformance/run` define something. Past M4 there is no program-level theorem at all.
> - **"Every new form joins the `⊥` list" is wrong as a pattern.** The proved theorem forces each form
>   that a program without definitions can reach into `reval` in the same PR, unless it is given a
>   `⊥`. Process builtins (#802), curly types (#808), symbols (#813) and field access (#815) all went
>   in that way. Only forms behind a definition escape, through `has_def` and `⊥`, and #740 chose that
>   on purpose.
> - **The experiment ran.** `r_type_decl` closed in 160 lines (128 without comments). The theorem check
>   was no slower, and five planted bugs, a lowering bug among them, were refused (`a174896`).
>   Declarations are cheap. Calls are the cost, forecast at 1,100–1,900 lines with a program-level
>   invariant. And a declaration's coverage counts for real runs only once a bridge from `eval_ir` to
>   `eval_ir_in` exists.
> - **Keep the ADR, now, but name `specs.run_program` as the reference,** not "`eval_ir`". `reval` is
>   not source level: it runs trees after desugaring and scope resolution, and `lower-refines` proves
>   linearizing only. Today three documents name three different references.
> - **Replace the blocking gate with a warning.** The precedent (`--missing --since`) is a warning, and
>   a blocking gate would have held M6 on calls. Instead: honest ledger text, an `open:` row that turns
>   `stack.lowering`'s status to `open`, and a presubmit warning for each escape that cites no issue.
> - **Re-sequence the draft's item 4.** A bridge lemma and a program-level theorem for programs without
>   definitions fit during M7. `reval` running method bodies should wait for RFC 02's machine and
>   #664's fuel, and come before M10, so that calls are proved once. Quick fixes 01 and 02 overstate
>   the coverage, and 13 can't work as written (see Related proposals).

*Scratch draft, 2026-12-23, against `main` at `7f00e9a`, revised by its review the same day. Not a
decision. Paths without a prefix are under `crates/verne/`; line numbers are at `7f00e9a`. Research
behind it, in `docs/frontier/research/`: proofeng (R1, P3), programs (§1, R2), heap (P3). The
experiment's record is [../reviews/04/README.md](../reviews/04/README.md).*

## Context

Verne is Julia 1.14's core, written in Rattle (a verified language) with specs and proofs in AnTT. It has
three semantics, each an AnTT spec:

- the **tree evaluator** `eval` over parsed `Expr` (`eval/specs/Eval.antt`), the first one, for M4;
- **`reval`** over resolved code, after desugaring and scope resolution (`lower/specs/Reval.antt`);
- **`eval_ir`** over IR (`eval/specs/EvalIr.antt`), in two modes: without method bodies (`eval_ir`) and
  with the program's bodies (`eval_ir_in`, `EvalIr.antt:538`).

A program's run is `specs.run_program` (`lower/specs/Run.antt:139`), which the `verne` binary runs and
the CLI's claims rest on (`cli.interpret`). Each statement is desugared, resolved, linearized and run by
`eval_ir` until the program's first definition, and by `eval_ir_in` from that statement on
(`run_code`, `next_bodies`, `Run.antt:90-99`). SPEC.md says "the meaning of a program is the meaning of
its IR" (`docs/SPEC.md:155-156`).

Two theorems connect the semantics. `lower-refines` (`lower/proofs/Refine.antt:5038`) says that a
resolved statement, linearized and run by `eval_ir`, does what `reval` does with it. `program-lowers`
(`lower/proofs/Front.antt:2205`) says that an M4 program run by `run_program` does what the tree
evaluator does. The proof ledger (`docs/PROOFS.md`, built by `tools/python/proof_ledger.py`) records
which claims are proved.

Milestones involved (`docs/SPEC.md:244-256`): **M6** types (#740, landing now) and **M7** functions and
dispatch, whose definitions are the gap today, and every milestone after, M8–M12, each of which adds
forms.

## Problem

The theorems between the semantics cover less than they seem to, and the documents don't say where
they stop.

- **`lower-refines` speaks only to statements before a program's first definition.** It is stated over
  `eval_ir` without bodies (`Refines`, `Refine.antt:5022`). `has_def` is true for methods, `function f
  end`, `abstract type` and `struct` (`lower/specs/Desugar.antt:423-427`), and from such a statement on,
  `run_program` uses `eval_ir_in` (`Run.antt:90-99`), which no theorem mentions. 24 of the 70 programs
  in `tests/conformance/run` define something.
- **Within `eval_ir`, `Supp` is `⊥` for the five definition forms** (functions, abstract types, structs,
  `new` and methods), under the comment "`reval` has no methods". Covering one of them alone gains no
  coverage of real runs, since those statements always run under `eval_ir_in`.
- **No program-level theorem past M4.** `lower-refines` is per statement. `program-lowers` composes it
  over a file only for M4 statements (`StmtOk`, `Front.antt:1974`).
- **`lower-refines` proves linearizing only.** Its subject is a resolved tree (`r : Res`). Desugaring
  and scope resolution are proved equal to their specs and checked against Julia, and related to a
  semantics only for M4, through `program-lowers`.
- **The documents disagree.** `docs/SPEC.md:155-157` says lowering "has no semantic theorem".
  `docs/PROOFS.md:12` calls the tree evaluator "the reference interpreter" and reads as if it covered the
  language. #740's discussion calls the tree evaluator "the definitional interpreter". The ledger's
  `assuming:` text for `lower.lower-refines` names only size bounds, not `Supp` or the mode without
  bodies. `lower/README.md:179` says `Supp` "covers every form `lower` lowers", while `:296` says it
  leaves definitions out.
- **No open issue tracks the debt.** The comment beside the `⊥` cases points at #656, which is closed.

What is *not* broken: forms that run without definitions keep up. The theorem is proved in every build,
so a change to `eval_ir` on a path that a program without definitions can reach fails the build until
`reval` matches it. #740's layers 3 and 4 were designed around this constraint. The leak is `has_def`,
and it widens with every feature that only exists behind a definition: methods, closures and struct
instances now; mutable instances (M8), parametric types and methods (M9), and a `throw` inside a
function caught outside it (M10). Proofs about Julia *functions* (RFC 11) can't start until `reval`
runs method bodies.

## Evidence

- **The five gaps.** `lower/proofs/Refine.antt:4711-4716`:
  ```
  -- Definitions (#656) aren't covered: `reval` has no methods.
  Supp (suc n) c (sc.r_fn_decl f) = ⊥
  Supp (suc n) c (sc.r_type_decl t s) = ⊥
  Supp (suc n) c (sc.r_struct_decl w t s m ns ts) = ⊥
  Supp (suc n) c (sc.r_new t ns) = ⊥
  Supp (suc n) c (sc.r_method f w ns ts body) = ⊥
  ```
  `lower-refines` (`Refine.antt:5038`) takes `Supp` as a premise. `reval` has no clause for any of them:
  its catch-all throws `Unsupported` (`lower/specs/Reval.antt:448`). They were added by #671, #766,
  #769 and #779 (2026-12-22). #656 ("M7 layer 4d: lowering function definitions") is closed.
- **The two modes.** `run_code fuel ci none p` is `eval_ir`; `run_code fuel ci (some bs) p` is
  `eval_ir_in` (`Run.antt:90-92`). `next_bodies none true xs = some xs` (`:98`) switches at the first
  statement that `has_def`, that statement included. `eval_ir`'s `user_call` throws `Unsupported` for a
  program's function with no bodies (`EvalIr.antt:297`, `has_bodies`), and `reval`'s `value_call_r`
  does the same (`Reval.antt:115-116`). `eval_ir_in` dispatches.
- **The choice was deliberate.** #740, plan of 2026-12-23: "A program that declares a type can count as
  one with definitions (`has_def`), as a method definition does. That keeps declarations and their
  instances outside the theorem, as methods are today."
- **Forms without definitions land in `reval` in the same PR.** #802 (process builtins: 31 lines of
  Refine changed), #808 (curly types: 217 lines added across Refine, `Tuples`, the twin and its proof),
  #813 (symbols: 62 added), #815 (field access: 3 added). Since `7f00e9a`, `main` has added curly types and symbols
  to `reval` (`a2da323`). #740, layer 3 design: "if eval computed these and `reval` refused them, the
  theorem would fail."
- **The tree-evaluator theorem is M4.** `StmtOk x = (n : ℕ) × M4 n x × …` (`Front.antt:1974`) is
  `program-lowers`' premise for each statement (`Front.antt:2205`). Its statements define nothing
  (`flat-no-def`), so they stay on the `eval_ir` path.
- **The ledger.** `docs/PROOFS.md:12`: "`stack.lowering` | lowering follows Julia's scope rules, and
  lowered code runs as the reference interpreter | composed | `lower.lower`, `lower.program-lowers`,
  `lower.julia`". `proof_ledger.py --claim stack.lowering` already propagates the weakest status
  ("assuming", then "checked"), but `lower.lower-refines`' assumption is "the code meets its size bounds"
  (`lower/PROOFS.md:12`), with no word of `Supp` or the mode.
- **SPEC.md.** `docs/SPEC.md:155-157`: "So lowering is part of the definition and has no semantic
  theorem. Its claims are structural."
- **The theorem can't be imported, and can't be re-exported either.** `lower-refines` is in
  `lower/proofs/`. Only `lemmas/` are importable by other crates (`AGENTS.md:43`). `lemmas/` is
  `specs/Lemmas/`, checked with the specs (`rattle/bazel/proofs.bzl:186-190`, `rules.bzl:396`), and no
  lemma in the repository imports a `proofs/` module. So exporting the theorem means moving its proof
  (`Refine.antt`, 5,078 lines, with `RevalLen.antt` and part of `proofs/Reval.antt`).
- **The precedent is a warning.** `tools/python/proof_ledger.py --missing --since REF` lists contracts
  no ledger row cites (`proof_ledger.py:6-9`). Presubmit prints them as warnings and goes on
  (`tools/shell/presubmit.sh:114`, `|| true`).
- **Simulation machinery is being generalised.** #804 item 3 asked for simulation lemmas parameterised
  by their last step. It merged after `7f00e9a` (#809, Refine −21 lines).
- **The experiment** (below): `r_type_decl` covered in 160 lines, measured.

## Proposal

1. **An ADR naming the reference semantics.**
   - The reference is `specs.run_program` (`lower/specs/Run.antt`): each statement lowered and run by
     `eval_ir` with the program's bodies, and later with the heap (RFC 03). It is what runs, what the
     CLI's claims rest on, and what SPEC.md already says.
   - `reval` is the structured presentation of lowered code: the tree after desugaring and scope
     resolution, run with the same choices `lower` makes. It is the device that proves linearizing
     correct. It must come to cover every form `lower` lowers, statements after definitions included.
   - The tree evaluator is an M4 cross-check, frozen and stated as such. It still costs upkeep: each new
     process field or `Value` variant touches `Front.antt` (#801 was a whole PR for this, and 087f6c5
     changed 53 lines of Front).
2. **Say where the theorems stop, now.** Fix SPEC.md's sentence (quick fix 01, corrected below).
   Reword `docs/PROOFS.md`'s `stack.lowering` and the `assuming:` text of `lower.lower-refines` and
   `lower.program-lowers`, to name `Supp`, the mode without bodies, and M4. Add a row
   `lower.refines-definitions` with status `open: #N` that `stack.lowering` rests on, so the stack's
   transitive status reads `open` until calls are covered. Fix `lower/README.md:179` and
   `lower/specs/Reval.antt:9-10`, which says keyword calls, `for` and destructuring are "not yet" in.
3. **A warning, not a gate.** A presubmit check lists each `Supp … = ⊥` clause and each constructor for
   which `has_def` is true, and warns for any that has no open issue cited beside it, as
   `--missing --since` warns. A milestone may close with `⊥` forms if each has its issue.
4. **Reach real runs, during M7, cheaply:**
   - **(a) A bridge lemma:** a run of code with no `define_method`, under `eval_ir_in`, ends as under
     `eval_ir` whenever the `eval_ir` run doesn't end in `Unsupported`. The two differ only at a call of
     a program's function and at `define_method`'s vararg flag (`step_with`, `EvalIr.antt:449-465`).
     Forecast: 100–150 lines, a fuel induction like `run_from-walk`. With it, `lower-refines` covers
     every statement without definitions that calls none of the program's functions, after a program's
     first definition too, and the experiment's `r_type_decl` coverage starts to count.
   - **(b) A program-level theorem over `reval`:** `run_program` of a program whose statements `Supp`
     covers does what `reval` does with them in turn. Forecast: 250–500 lines, after `Front.antt`'s
     M4 version (about 250 lines, `Front.antt:1971-2217`).
5. **`reval` runs method bodies, once.** It runs them as resolved trees, sharing `run_builtin`,
   `call_process` and dispatch with `eval_ir`. Do it over RFC 02's machine, with one stack-generic lemma,
   "running a body above any stack `k` returns to `k`", and after #664 fixes the fuel's shape in
   `Refines`. Then cover `r_method`, `r_struct_decl` and `r_new` with it. (`r_fn_decl` needs no call
   and can come with 4a.) Forecast: 1,100–1,900 lines (see the Experiment). Decide after RFC 02's
   experiment; finish before M10.
6. **Export the theorem by moving it.** With #795's proposed split of `lower`, put the refinement in the
   new crate's `lemmas/`, not a re-export (quick fix 13, corrected below).

## Alternatives

- **Drop the refinement and rely on difftests.** This contradicts SPEC's reason for having specs, and it
  would give up what the experiment showed: a lowering bug refused by the proof.
- **Make `reval` the reference.** Rejected: a reference has to cover what runs. `reval` throws
  `Unsupported` for every definition and every call of a program's function, so each `eval_ir`-only
  feature would be a hole in the definition. `reval` is also no closer to source than the IR for the
  parts a reader finds hard: desugaring (`for`, `x.f`, keyword calls) happens before it.
- **A blocking gate**, as the draft proposed. A milestone couldn't close with a `⊥` form. M6 would then
  have waited on calls, since `r_new` and `r_struct_decl` define a constructor method. Every escape so
  far was chosen and written down in lower's README, so a warning that keeps them visible is enough.
- **Only the documentation fixes.** Cheapest. But RFC 11 never starts, and M10's exceptions stop at
  function boundaries in the theorem.
- **A generic simulation framework, with `Sim` lemmas parameterised by the step** (#804 item 3, now
  merged as #809). It combines with item 5 rather than replacing it.
- **Translation validation per program** (a checker proved sound once). Its claim is weaker, about one
  run rather than every program, and SPEC.md would have to say so. For user macros, expansion *is*
  evaluation of Julia code, so there is no second semantics to validate against. It fits a fast
  expander checked against a slow definitional one (RFC 07).

## Experiment

**Run, in this review.** `r_type_decl` (`abstract type`) is covered in `lower-refines` on
`review/rfc-04`, commit `a174896`. The record is [../reviews/04/README.md](../reviews/04/README.md).

- **Measured:**
  - 160 lines added and 14 removed, 128 without comments or blank lines. Refine +81, the `reval` spec
    +31, the executable twin `src/reval.rt` +34, `RevalLen` +6, the twin's positional proof reshaped
    (6 lines), and two functions of `eval_ir.rt` made `pub`.
  - The theorem check of `lower` took 132.1 s, against 129.8 s at the baseline, within noise.
  - Two `.dev` iterations.
  - Five planted bugs were each refused in `Refine.antt`, among them a lowering bug: `abstract type T
    end` lowered with `Core.Int64` as its supertype.
- **How:** `reval`'s clause runs `eval_ir`'s own `declare_type_v` on the process, on a machine with no
  frame (`on_process`). The semantics is written once, as item 5 asks. A three-line `grind_qf` lemma
  shows that `declare_type_v` reads and changes only the process. The same adapter should fit
  `declare_function`, `declare_struct` and `define_method`, which are also process-only.
- **Hidden per-form costs** the draft missed: the executable twin and its proof change with every
  `reval` clause, and the twin's proof is positional, so a new arm reshapes the default arm.
- **The catch:** `abstract type` statements run under `eval_ir_in`, so this coverage reaches no real
  run until the bridge lemma (4a) exists.

**Forecast, not measured.** Each figure is from the code's shape and the measured lemmas:

| Piece | Lines | Why |
|---|---|---|
| `r_fn_decl` | 150–250 | Like `r_type_decl`, plus a `latestworld` step and the function's value read. |
| Bridge lemma (4a) | 100–150 | A fuel induction over `run_from_with`; steps agree but at user calls and `define_method`. |
| Program-level theorem (4b) | 250–500 | `Front.antt`'s M4 composition is about 250 lines. |
| `r_method`, `r_struct_decl`, `r_new` and calls (5), recursive `runner` | 1,100–1,900 | 300–400: `reval` with bodies, dispatch through the shared functions, depth and fuel, the twin. 500–1,000: Refine, generalising the start frame to the arguments, the call's simulation and an induction on call depth. 300–500: a program-level invariant relating `eval_ir_in`'s bodies to `reval`'s resolved bodies, which needs 4b. |
| The same over RFC 02's stack | about the same | The depth induction becomes one stack-generic lemma, but `Refine.antt`'s walk-based `Sim` must first move to the new machine. The saving is in not doing calls twice. |

The draft's criterion ("a few hundred lines or fewer supports a gate") is met for a declaration and
missed for calls. So: declarations are cheap and can come with the bridge in M7. Calls are the cost,
and should be done once, on the final machine.

## Decide by

- **Now:** the ADR, the SPEC.md and ledger wording, and the warning. Each costs a page or a short
  script, and today's documents are wrong.
- **Before M7 closes:** the bridge lemma and the program-level theorem (4a, 4b), with the `r_type_decl`
  spike landed alongside. They are cheap, and they turn per-statement coverage into coverage of
  programs.
- **With RFC 02's decision, before M10:** `reval` runs method bodies (5). Not now: RFC 02 and #664 both
  change the call relation and `Refines`' fuel, so calls proved over today's recursive `runner` would be
  proved twice. M10 is the limit, because a `throw` caught across a call is outside the theorem until
  calls are in.

## Open questions

- Is the tree evaluator worth its upkeep as a frozen M4 cross-check? It found a bug in the tree
  evaluator itself (#499). It is also used by eval's M4 difftest driver and by lower's
  `LowersAsEvaluated` test. Retire `program-lowers` once 4b exists?
- Where should the debt be tracked? One `proof-debt` issue per escape (four `⊥` forms and `has_def`), or
  one issue under M7 with a checklist?
- Should `has_def` stay true for type and struct declarations once the bridge lemma exists? A
  declaration's statement would then stay on the `eval_ir` path, and only methods would switch it.

## Related proposals

- **RFC 02, the machine:** frames and calls as data in the spec. Calls should enter the refinement proof
  once, over that machine, not over today's recursive `runner` first. RFC 02's item 8 (`Unwinds`) is the
  same kind of naming that makes M10 cheap here.
- **RFC 03, heap and state interfaces:** keeps processes *equal* across `reval` and `eval_ir` (`Agree`
  compares whole processes, `Refine.antt:100`), so `reval` must allocate exactly where the IR does. A
  vector literal at top level needs no definition, so M8 will force it into `reval` in the same PR, as
  the M6 builtins were.
- **RFC 07, staged top level:** macro expansion as evaluation, where translation validation fits only a
  fast path (see Alternatives).
- **RFC 11, proofs about programs:** a program logic over `reval`, which needs `reval` to run method
  bodies (item 5) and the theorem to be importable (item 6).
- **Quick fix 01** (SPEC.md): its replacement text says `lower-refines` "covers every form except the
  five definition forms". It should say that it covers linearizing, for statements a program runs before
  its first definition, and that `program-lowers` covers M4 programs.
- **Quick fix 02** (`stack.lowering`): its reworded row, "for every form but function, type and struct
  definitions, `new` and methods", overstates the coverage in the same way. It should also fix the
  `assuming:` text of `lower.lower-refines` and add the `open:` row (item 2).
- **Quick fix 13** (export): "Re-export the theorem from `lower/lemmas/` … Keep the proof where it is"
  can't work, since `lemmas/` can't import `proofs/`. The proof has to move, best with #795's split.
- **#795** (split `lower`): its seam, `reval` with `Refine` and `Front` as `lower_reference`, is
  where item 6 should put the theorem. `lower` is already twice its line budget (20,238 lines with the
  spike, against 10,000; `presubmit.sh --static`), and item 5 adds an estimated 1,100–1,900, so the
  split should come first.
- **#664** (one fuel budget): changes `Refines`' shape; do it before item 5.
- **#346** (fuel monotonicity, open): needed to compose claims across calls.

## Would become

- An ADR naming the reference semantics.
- A documentation PR: SPEC.md, `docs/PROOFS.md`, `lower/PROOFS.md`, the two stale comments, and the
  `open:` row. These are quick fixes 01 and 02, corrected.
- A T2 issue for the escape warning.
- A `proof-debt` issue (or one per escape) under M7, which the `⊥` comment cites.
- An issue under M7 for the bridge lemma and the program-level theorem, with the `r_type_decl` spike.
- An item under RFC 02's decision for `reval` running method bodies.

## Follow-up work

The RFC is complete when the declaration spike is on current `main`, the bridge lemma and the
program-level theorem are proved with their sizes measured, `has_def`'s question is answered by a
measurement, and the calls forecast (item 5) is either measured over RFC 02's machine or stated as
blocked on it.

Line numbers below are at `origin/main` `4b500b9`.

1. [ ] **Land the `r_type_decl` spike on current `main`.** Cherry-pick `a174896`. At `4b500b9` it
   conflicts in two files, both mechanical: the imports of `lower/specs/Reval.antt` (`main` added
   `set_defs` and `r_quoted`), and the twin's positional proof in `lower/proofs/Reval.antt` (`main`
   added an arm, so the new `TypeDecl` arm sits one `inr` deeper and the default arm's list is one
   shorter). `tools/python/split_default.py` (#812) reshapes the second. Then rerun
   `reviews/04/plants.json`.
   - Starts from: `a174896` (`spike: reval and lower-refines cover abstract type declarations (RFC 04
     experiment)`).
   - Forecast: measured at 160 lines added and 14 removed, two `.dev` iterations, one build of `lower`.
   - **Done when:** `bazel build //crates/verne/lower` proves it on the new base, and the five plants in
     `reviews/04/plants.json` are each refused.
2. [ ] **Prove the bridge lemma (Proposal 4a).** A run of code with no `define_method` under
   `eval_ir_in` ends as under `eval_ir`, whenever the `eval_ir` run doesn't end in `Unsupported`. The
   steps differ only at a call of a program's function (`user_call`, `eval/specs/EvalIr.antt:270-274`)
   and at `define_method`'s vararg flag (`step_with`, `EvalIr.antt:450`). It is a fuel induction over
   `run_from_with`, like `run_from-walk` (`eval/lemmas/Walk.antt:38`). The two modes leave different
   `Process.bodies` (`with_bodies`, `lower/specs/Run.antt:90-92`), so the lemma must state the ending
   process up to that field **[inferred]**. Then a corollary: `lower-refines`
   (`lower/proofs/Refine.antt:5214`) holds under `eval_ir_in` for such statements. The lemma states
   only `eval_ir`, so it can go in `eval/lemmas/` beside `Walk.antt`, with the corollary in
   `lower/proofs/` **[inferred]**.
   - Starts from: nothing on the branch.
   - Forecast: the RFC forecasts 100–150 lines.
   - **Done when:** `bazel build //crates/verne/eval` and `//crates/verne/lower` prove the lemma and the
     corollary, a planted bug is refused for each (for example the `define_method` premise dropped, or
     the claim extended to `Unsupported` runs), and the RFC states the measured lines.
3. [ ] **Cover `r_fn_decl`.** As item 1 does for `abstract type`: `reval` runs `eval_ir`'s own
   `declare_m` (`EvalIr.antt:329`; `declare_stmt`, `eval/src/eval_ir.rt:668`) on the process through
   `on_process`, with the twin's arm in `lower/src/reval.rt` and its proof in `lower/proofs/Reval.antt`,
   and `Supp`'s `⊥` (`Refine.antt:4845`) removed. Proposal 5 says it needs no call and can come with 4a.
   - Starts from: item 1.
   - Forecast: the RFC forecasts 150–250 lines (a `latestworld` step and the function's value read
     beyond `r_type_decl`).
   - **Done when:** `lower` proves it, a planted bug is refused for each new lemma, among them a
     lowering bug in `function f end`'s code, and the RFC states the measured lines.
4. [ ] **Prove the program-level theorem over `reval` (Proposal 4b).** `run_program` of a program whose
   statements `Supp` covers does what `reval` does with them in turn. It follows `Front.antt`'s M4
   composition (`StmtOk`, `Front.antt:1976`, and `program-lowers`, about 250 lines), in a new module in
   `lower/proofs/`. A spec function that runs `reval` over a program's statements in turn has to be
   written in `lower/specs/` first **[inferred]**. With items 2 and 3, the programs covered include those
   that declare abstract types and functions and call none of them.
   - Starts from: items 1–3.
   - Forecast: the RFC forecasts 250–500 lines.
   - **Done when:** `lower` proves it, a planted bug is refused for each new claim, and the RFC states the
     measured lines and how many of `tests/conformance/run`'s programs it covers whole.
5. [ ] **Answer `has_def` for declarations by measuring it.** With item 2 proved, set `has_def (type_decl
   t s) = false` (`lower/specs/Desugar.antt:426`) on the branch, so a declaration keeps its statement on
   the `eval_ir` path. Count the proofs it breaks (`flat-no-def`, `Front.antt:1884`, among them), and
   check that every program in `tests/conformance/run` prints the same. `struct_decl` defines a
   constructor method, so it stays **[inferred]**.
   - Starts from: items 1 and 2.
   - Forecast: one or two builds of `lower` **[inferred]**.
   - **Done when:** the RFC states what the change costs in lines and broken proofs, and the choice made
     (see Open questions).
6. [ ] **Draft the ADR naming the reference.** `adr/NNNN-reference-semantics/README.md`, the next free
   number, with its line in `adr/README.md` **[inferred]**. It names `specs.run_program`
   (`lower/specs/Run.antt:140`) as the reference, `reval` as the structured presentation that proves
   linearizing, and the tree evaluator as a frozen M4 cross-check, or retires `program-lowers` if item 4
   makes it redundant. Add ledger rows for items 2 and 4 in `lower/PROOFS.md` (and `eval/PROOFS.md` if
   the lemma lives there), and an `open:` row for definitions that `stack.lowering` rests on. The
   SPEC.md and `docs/PROOFS.md` wording is quick fixes 01 and 02, corrected; this item doesn't redo it.
   - Starts from: nothing on the branch.
   - Forecast: a page (the RFC: "each costs a page or a short script").
   - **Done when:** the ADR is on the branch, the RFC links it, and `tools/python/proof_ledger.py --claim
     stack.lowering` reads `open`.
7. [ ] **Prototype the escape warning (Proposal 3).** A static check that lists each `Supp … = ⊥` clause
   in `lower/proofs/Refine.antt` and each constructor for which `has_def` is true
   (`lower/specs/Desugar.antt:423-428`), and warns for each without an issue number cited beside it. It
   runs from `tools/shell/presubmit.sh` as a warning, as `--missing --since` does
   (`presubmit.sh:114`, `|| true`). Written in TypeScript, as T6 moves the tools there (#829)
   **[inferred]**.
   - Starts from: nothing on the branch.
   - Forecast: "a short script" (the RFC).
   - **Done when:** it lists the `⊥` forms left after items 1 and 3 (`r_struct_decl`, `r_new`,
     `r_method`) and `has_def`'s constructors, and the RFC quotes its output.
8. [ ] **`reval` runs method bodies, once (Proposal 5).** Cover `r_method`, `r_struct_decl` and `r_new`
   and calls of a program's functions over RFC 02's machine, with one stack-generic lemma ("running a
   body above any stack `k` returns to `k`") and the program-level invariant relating `eval_ir_in`'s
   bodies to `reval`'s resolved bodies, which needs item 4. Not over today's recursive `runner`, which
   would prove calls twice.
   - Starts from: items 1–4, and RFC 02's proved stack loop.
   - Forecast: the RFC forecasts 1,100–1,900 lines: 300–400 for `reval` with bodies and the twin, 500–1,000
     in `Refine.antt`, 300–500 for the program-level invariant. Over the stack machine, "about the same".
     A separate session or more **[inferred]**.
   - **Done when:** `Supp` has no `⊥` for a definition form, `lower` proves it with a planted bug refused
     for each new claim, and the RFC states the measured lines against the forecast.

**Depends on:** items 1–7: nothing that must land first. Quick fixes 01 and 02, corrected in
`scratch/frontier`, carry the SPEC.md and `docs/PROOFS.md` wording, and the new ledger rows must agree
with them. If RFC 02's follow-up lands its stack loop first, item 2 is stated over that machine
**[inferred]**. Item 8: RFC 02's follow-up (the stack loop proved), #664's fuel restatement in
`Refines`, and #795's split of `lower`, which should come first (`lower` has 21,169 lines at `4b500b9`,
against a 10,000-line budget). Moving the theorem into a `lemmas/` folder (Proposal 6) is quick fix 13,
corrected, with #795, and isn't part of this work.

**Touches:**
- `lower/specs/Reval.antt` (`type_decl_r`, an `r_fn_decl` arm, `on_process`), `lower/src/reval.rt`
  (the twin's arms), `lower/proofs/Reval.antt` (the twin's positional proofs), `lower/proofs/RevalLen.antt`,
  `lower/proofs/Refine.antt` (`Supp`, node lemmas, the corollary).
- A new module in `lower/proofs/` for item 4, and a spec function in `lower/specs/` (`Run.antt` or
  `Reval.antt`) **[inferred]**; `lower/proofs/Front.antt` and `lower/specs/Desugar.antt` (item 5's
  experiment only).
- `eval/src/eval_ir.rt` (`declare_type_v`, `core_name` and `declare_stmt` made `pub`); a new module in
  `eval/lemmas/` for the bridge **[inferred]**; `eval/specs/EvalIr.antt` read, not changed.
- `lower/PROOFS.md`, `eval/PROOFS.md`, `lower/README.md` (`Supp`'s description, `:179`).
- `adr/NNNN-reference-semantics/README.md` (new), `adr/README.md`.
- A new checker under `tools/typescript/src/` **[inferred]**, and one warning line in `tools/shell/presubmit.sh`.
- Item 8, later: `lower/specs/Reval.antt`, `lower/src/reval.rt`, `lower/proofs/Refine.antt`,
  `lower/proofs/Reval.antt`, and whatever RFC 02's machine puts in `eval/specs/EvalIr.antt` and
  `eval/lemmas/Walk.antt`.

## Review: claims checked

Checked against `7f00e9a` (`git show 7f00e9a:…`), GitHub read-only on 2026-12-23, and `origin/main` at
`a2da323` for drift. No claim in this RFC is about Julia's behaviour, so none needed the reference Julia.

| # | Claim | Verdict | Evidence |
|---|---|---|---|
| 1 | Three semantics: `eval` (`eval/specs/Eval.antt`), `reval` (`lower/specs/Reval.antt`), `eval_ir` (`eval/specs/EvalIr.antt`). | confirmed | The files' headers; `lower/README.md:142-151`. |
| 2 | `eval_ir` is what the `verne` binary runs. | partly | The binary runs `specs.run_program` (`lower/specs/Run.antt:139`; `cli/PROOFS.md`, `cli.interpret` rests on `lower.run_program`), which uses `eval_ir` until the first definition and `eval_ir_in` after (`Run.antt:90-99`). |
| 3 | SPEC.md: "the meaning of a program is the meaning of its IR". | confirmed | `docs/SPEC.md:155-156`. |
| 4 | `lower-refines` (`Refine.antt:5038`): lowered code under `eval_ir` does what the resolved tree does under `reval`. | confirmed, narrower than it reads | Its subject is `r : Res`, after desugaring and resolution, so it proves linearizing only. It is over `eval_ir`, without bodies (`Refines`, `Refine.antt:5022`; `EvalIr.antt:524`). On `main` it is at line 5135. |
| 5 | `program-lowers` (`Front.antt:2205`) relates whole programs to the tree evaluator. | confirmed | For M4 programs only (claim 12). |
| 6 | Milestones at `docs/SPEC.md:244-256`. | confirmed | The table, M4 at line 248 and M12 at 256. |
| 7 | "M6 types and M7 functions and dispatch (landing now, #740)". | partly | #740 is "M6: abstract type, struct, and typeof / isa / <: as callables", part of M6 (#25). M7 is #26 (#745: "Part of M7 (#26)"). |
| 8 | `Supp` is `⊥` for the five definition forms (`Refine.antt:4711-4716`). | confirmed | Lines 4711-4716. On `main` (`a2da323`): 4789-4794. |
| 9 | …"because `reval` has no methods". | partly | That is the comment's reason. But `reval` has no clause for declarations either (`Reval.antt:448`, catch-all `Unsupported`), and #740 chose the exclusion on purpose (plan comment, 2026-12-23T00:58). |
| 10 | `lower-refines` takes `Supp` as a premise. | confirmed | `Refine.antt:5039`. |
| 11 | (Brief) Does anything else cover definitions? | confirmed: nothing semantic | `lower.definitions` is "`run_one` is its spec" (proved) and `lower.definitions-julia` is checked by `runs_definitions`, 9 programs (`lower/PROOFS.md:10-11`). No theorem relates them to `reval` or `eval`. |
| 12 | `program-lowers` covers only M4. | confirmed | `StmtOk` requires `M4 n x` (`Front.antt:1974-1979`; `M4` at `:346`). |
| 13 | `stack.lowering` (`docs/PROOFS.md:12`) reads as covering the language. | confirmed, with more | It rests on `program-lowers`, not on `lower-refines`, and calls the tree evaluator "the reference interpreter". Its transitive status already shows "assuming", but the assumption named is size bounds only (`proof_ledger.py --claim stack.lowering`; `lower/PROOFS.md:12`). |
| 14 | `docs/SPEC.md:156` says lowering "has no semantic theorem". | confirmed | `docs/SPEC.md:155-157`. |
| 15 | "Nothing shows it." | partly | `lower/README.md:296` says the refinement theorem leaves definitions out. SPEC.md and `docs/PROOFS.md` don't, and `lower/README.md:179` says the opposite. |
| 16 | #656 is closed, and no open issue tracks the gap. | confirmed | #656 closed 2026-12-22T15:42Z. Open issues searched for `lower-refines`, `Supp`, `reval`, `refinement`, `proof-debt`, `reval methods` and `definitions refinement`: none tracks it; #740, #745 and #795 mention it in passing. |
| 17 | Only `lemmas/` are importable, and `lower/lemmas/` has only `RunAt.antt`. | confirmed | `AGENTS.md:43`; `ls crates/verne/lower/lemmas`; `lemmas/` is `specs/Lemmas/` (`rattle/bazel/proofs.bzl:186-190`, `rules.bzl:396`). |
| 18 | Quick fix 13: re-export from `lemmas/`, keeping the proof in `proofs/`. | wrong | No `lemmas/` file in the repository imports a `crate.proofs` module (`grep -rl 'crate\.proofs' crates/*/*/lemmas`: none). Lemmas are checked with the specs, which `proofs/` depends on. The proof must move. |
| 19 | "Every M8–M12 form will land in `eval_ir` first and join the `⊥` list." | wrong as a pattern | Forms reachable without definitions joined `reval` in the same PR: #802, #808, #813, #815 (diffs of 087f6c5, 91bf164, fd36227, 23a6c5d). Only definition forms joined `⊥`: #671, #766, #769, #779 (`git log -S` on `Refine.antt`). |
| 20 | "Today there are five `⊥` cases." | partly | Five forms. There is also a shape exclusion, a chain ending in a lone operator (`Links P (op ∷ []) = ⊥`, `Refine.antt:1941`). And `has_def` is a larger escape that the count leaves out (claim 21). |
| 21 | (Found) `run_program` leaves `eval_ir` at the first definition. | confirmed | `has_def` is true for `method`, `fn_decl`, `type_decl` and `struct_decl` (`Desugar.antt:423-427`); `next_bodies none true xs = some xs` (`Run.antt:98`); `run_code … (some bs)` is `eval_ir_in` (`:92`). 24 of 70 files in `tests/conformance/run` define a function, type or struct (by `grep`, approximate). |
| 22 | `proof_ledger.py --missing --since REF` lists uncited contracts, and presubmit warns (`proof_ledger.py:6-9`). | confirmed | A warning, not a gate: `tools/shell/presubmit.sh:114` ends `\|\| true`. |
| 23 | #804 item 3 asks for simulation lemmas parameterised by their last step. | confirmed | #804 is open. Item 3 merged after `7f00e9a` as #809 (`ffaefe8`). |
| 24 | `reval` can share `run_builtin`, `call_process` and dispatch with `eval_ir`. | confirmed | `Reflect.run_builtin` (`eval/specs/Reflect.antt:67`) is `reval`'s `invoke_r` (`Reval.antt:76-77`); `call_process` at `Reflect.antt:59`; `apply_type_d` shared on `main` (#806). |
| 25 | The experiment's declaration "touches only `Defs`, with no methods or new values". | partly | It also binds the name as a constant in the globals (`new_type`, `EvalIr.antt:393-404`, `define_const`). Its value is `nothing`. |
| 26 | Proofs about functions (RFC 11) can't start until `reval` runs method bodies. | confirmed | `value_call_r` throws `Unsupported` for any value not a builtin (`Reval.antt:115-116`). |
| 27 | RFC 03 keeps processes equal across `reval` and `eval_ir`. | confirmed, as today's design | `Agree` compares whole processes (`Refine.antt:100-103`). #740's mutable-struct design (2026-12-23T05:39): "Refine's `Agree` compares whole processes, so it carries the heap for free." |
| 28 | "Covering them later is a second proof campaign over specs that have shipped." | partly | True for calls. For forms without definitions there is no "later", since the build forces them in at once (claim 19). |
| 29 | `r_type_decl` closes in a few hundred lines or fewer. | confirmed, measured | 160 added lines, 14 removed; theorem check 132.1 s against 129.8 s; five planted bugs refused (`a174896`, `docs/frontier/reviews/04/README.md`). |
| 30 | Quick fixes 01 and 02: `lower-refines` "covers every form except the five definition forms". | wrong | It covers statements run before a program's first definition (claim 21), and linearizing only (claim 4). |
| 31 | Drift since `7f00e9a`. | noted | `main` at `a2da323`: Refine +159/−36 lines (curly types, symbols, #809); `Supp`'s five `⊥` unchanged, now at 4789-4794; `lower-refines` at 5135; `Process` gained a heap (#818). The argument is unchanged. |
