# RFC 04: One reference semantics, and refinement that keeps up with the language

> **Verdict: revise.** 2026-12-23. Reviewed by Opus at `7f00e9a`; follow-up without builds the same day on
> `rfc/04`, from `730fdc7`, with the code read at `origin/main` `1bde1a2` (after #864).
> - **No theorem covers a statement from a program's first definition on.** `lower-refines` is stated
>   over `eval_ir`, without method bodies. `run_program` runs a program's first definition, and every
>   statement after it, by `eval_ir_in`. That is 364 of the 671 top-level statements in
>   `tests/conformance/run` (54%), in 48 of its 98 programs. Past M4 there is no program-level theorem.
> - **#864 left the gap as it was, and made closing it cheaper.** `Supp`'s five `⊥` clauses, `Refines` and
>   `lower-refines` have the same text as before. But a program's statements now have a fold form
>   (`steps-foldM`), and all three evaluators run builtins by one function. The program-level theorem's
>   forecast falls from 250–500 lines to 180–300. Calls' stays about where it was, at 950–1,750 against
>   1,100–1,900. All of these are forecasts.
> - **The bridge is worth more statements than programs.** With it, `lower-refines` reaches 126 more
>   statements (19%), but no more whole programs. So the program-level theorem should be stated for a
>   run of statements from any process, not only for whole programs.
> - **The ADR is drafted** ([0004](../../../adr/0008-reference-semantics/README.md), Proposed). It names
>   `specs.run_program` as the reference, and keeps `reval` and the tree evaluator to check it. Three
>   `open:` ledger rows say what is missing, and `stack.lowering` now reads `open`.
> - **The escape warning works, and had to ask GitHub.** The five `Supp` clauses do cite an issue, #656,
>   which is closed. A check for a number alone would have passed them. On `main` it warns of all nine
>   clauses that leave a form out. On this branch all nine cite #975, so it warns of none.
> - **`has_def` should stay true for declarations.** After `abstract type A end`, `A()` is a `MethodError`
>   in Julia and in Verne. Without `has_def` it would be "not supported by verne yet". The bridge gives
>   the same coverage without that change.
> - **Still from the review:** forms that a program without definitions can reach do keep up, since the
>   proved theorem forces them into `reval` in the same PR (#802, #808, #813, #815). `reval` running
>   method bodies waits for RFC 02's machine, and comes before M10. The gate is a warning, not a block.

*Scratch, 2026-12-23. Not a decision. Paths without a prefix are under `crates/verne/`; line numbers are
at `1bde1a2` unless a commit is named. Research behind it, in `docs/frontier/research/`: proofeng (R1,
P3), programs (§1, R2), heap (P3). The review's experiment, and how the statements were counted, are in
[../reviews/04/README.md](../reviews/04/README.md).*

## Where this stands

*2026-12-23, with `main` at `1bde1a2` and `rfc/02` at `9ad372b`.* The work that needs no build is done and
is on `rfc/04`: the ADR (Proposed), three `open:` ledger rows, the escape warning, and this text. Nothing in
it is proved, and none of it is on `main`. What is left is below. Each item's scope and "done when" are in
[Follow-up work](#follow-up-work).

**Open questions**

| # | Question | Suggested | Who decides | What it holds up |
|---|---|---|---|---|
| Q1 | Is `specs.run_program` the reference semantics (ADR 0008)? | yes | the maintainer | merging the ADR and its rows; what RFC 11 may call "about the program" |
| Q2 | Keep the tree evaluator, frozen at M4? | yes, and ask again at #795's split | the maintainer | #795's split; whether RFC 01's `try` needs a case in `eval` |
| Q3 | Where is the proof debt tracked? | #975, a `proof-debt` checklist under #26 (filed 2026-12-23 with quick fix 02's issue, #976) | the maintainer | settled: the three rows name #975 |
| Q4 | Is "defines no method" a premise, or proved from `Supp`? | a premise first | item 2's session | how the bridge is stated |
| Q5 | In `reval`, does a call get a fuel budget of its own, or does the induction get a second index? | none yet. RFC 11's logic works with either, if `reval`'s fuel goes on limiting depth, so that a call's parts run at the same fuel | item 8's session, with RFC 02 | item 8 |
| Q6 | How does `reval` know the world a call dispatches in? `RState` has none, and `Agree` doesn't compare it. | none yet | item 8's session, with RFC 02 | item 8 |
| Q7 | Does a call's interning stay in the state that `Agree` compares? | yes, as RFC 03 recommends (`rfc/03`, `b452826`): `reval`'s calls go through one dispatch function shared with `apply`, so the two sides intern alike by construction | the maintainer, with RFC 03 | item 8 |

Settled: `has_def` stays true for declarations (item 5).

**Next steps, in order**

1. **Now, without a build:** the maintainer's answers to Q1–Q3, and quick fixes 01 and 02. Half of quick fix
   01 is on `rfc/07` (`9b82921`: SPEC.md's lowering section). `lower/README.md:179` and
   `lower/specs/Reval.antt:9-10` are left.
2. **As soon as builds are allowed, waiting for no other RFC:** merge `main` into `rfc/04`, whose code is
   still at `4b500b9`. Then a conformance program that calls a declared abstract type (item 5's pin), item 1,
   and item 3. RFC 02 changes `Refine.antt` in 12 lines, none near `Supp` or the spike's lemmas.
3. **On top of `rfc/02` as it is, with builds:** the bridge's lemma (item 2). `s_run` is already in
   `eval/specs/EvalIr.antt` there, and a step uses the bodies in only two places: a user call, and
   `define_method`'s vararg flag.
4. **After RFC 02's item 3:** the bridge's corollary for `eval_ir_in`, then item 4. Aim: before M7 closes.
5. **Before M10:** item 8, after #795's split, RFC 02's item 3 (which is #664's fix), and Q5–Q7.

**Dependencies**

| With | Direction | What exactly |
|---|---|---|
| RFC 02 | needs | item 3 there redefines `eval_ir_in` over `s_run`: item 2's corollary, item 4 and item 8 are stated over it. It must keep clearing `bodies` on entry and restoring them (`EvalIr.antt:535-538`). |
| RFC 03 | needs | Q7 confirmed, before item 8. `reval` must allocate and intern exactly where the IR does. |
| #795 | needs | the split of `lower`, before item 8 and for Proposal 6 |
| RFC 11 | is needed by | the export of `lower-refines` (Proposal 6). A claim about two statements needs item 4, and one about a function needs item 8. |
| RFC 01 | informs | with Q2 as suggested, `eval` gets no `try` |
| RFC 07 | shares a text | its SPEC.md section, ADR 0008 and quick fix 01 describe the same two theorems |

**When it merges:** a trial merge is clean against every other `rfc/NN` but `rfc/02`. With `main` and `rfc/02`
it conflicted in `adr/README.md`. Main's ADRs 0004 to 0007 landed on 2026-12-23, so this ADR is now 0008,
with its row after theirs. With `rfc/02` it also conflicts in
the two RFCs' own texts, since that branch was rebased: take each from its own branch.

**For the cross-RFC review**

- **01, 04:** item 4's premise "no statement ends as `Unsupported`" is about a *thrown* value today. If RFC 01
  makes it an abort, the premise and the bridge's condition change form **[inferred]**.
- **02, 04:** who proves the bridge's lemma? It belongs beside `s_step-none` and `s_run-flat`. And Q5, Q6.
- **03, 04:** confirm Q7, and that RFC 03's interfaces (lenses and zooms) still let `Agree` compare whole
  processes.
- **04, 07:** one text should own what the two theorems cover, with the others linking to it. RFC 07's
  SPEC.md text also says that `lower`'s claims are about *expanded* trees, which ADR 0008 doesn't say.
- **04, 11:** is a claim over `reval` "about the program"? Both now say no (`rfc/11`, `ce0500c`): its statement
  must name `run_program`, which takes items 2 and 4, and item 8 for functions. RFC 11 adds that such a claim
  must hold at the binary's fuel, where `Refines` says only "for some `k`". That needs #346 for `eval_ir`.
  Which RFC proves it?
- **Order before M10:** RFC 02's machine, #795's split, item 8, and RFC 01's handler rule all want to land
  there. Which gives way if M10 comes first? This RFC's answer is that a `throw` caught across a call then
  stays outside the theorem, as an `open:` row.

## Context

Verne is Julia 1.14's core, written in Rattle (a verified language) with specs and proofs in AnTT. It has
three semantics, each an AnTT spec:

- the **tree evaluator** `eval` over parsed `Expr` (`eval/specs/Eval.antt`), the first one, for M4;
- **`reval`** over resolved code, after desugaring and scope resolution (`lower/specs/Reval.antt`);
- **`eval_ir`** over IR (`eval/specs/EvalIr.antt`), in two modes: without method bodies (`eval_ir`, `:521`)
  and with the program's bodies (`eval_ir_in`, `:535`).

A program's run is `specs.run_program` (`lower/specs/Run.antt:149`), which the `verne` binary runs and
the CLI's claims rest on (`cli.interpret`). Each statement is desugared, resolved, linearized and run by
`eval_ir` until the program's first definition, and by `eval_ir_in` from that statement on
(`run_code`, `next_bodies`, `Run.antt:100-109`). SPEC.md says "the meaning of a program is the meaning of
its IR" (`docs/SPEC.md:155-156`).

Two theorems connect the semantics. `lower-refines` (`lower/proofs/Refine.antt:4938`) says that a
resolved statement, linearized and run by `eval_ir`, does what `reval` does with it. `program-lowers`
(`lower/proofs/Front.antt:2085`) says that an M4 program run by `run_program` does what the tree
evaluator does. The proof ledger (`docs/PROOFS.md`, checked by `tools/python/proof_ledger.py`) records
which claims are proved.

Milestones involved (`docs/SPEC.md:244-256`): **M7** functions and dispatch, whose definitions are the gap
today, and every milestone after, M8–M12, each of which adds forms.

## Problem

The theorems between the semantics cover less than they seem to, and the documents don't say where
they stop.

- **`lower-refines` speaks only to statements before a program's first definition.** It is stated over
  `eval_ir` without bodies (`Refines`, `Refine.antt:4922`). `has_def` is true for methods, `function f
  end`, `abstract type` and `struct` (`lower/specs/Desugar.antt:423-427`), and from such a statement on,
  `run_program` uses `eval_ir_in`, which no theorem mentions.
- **Within `eval_ir`, `Supp` is `⊥` for the five definition forms** (functions, abstract types, structs,
  `new` and methods), under the comment "`reval` has no methods". Covering one of them alone gains no
  coverage of real runs, since those statements always run under `eval_ir_in`.
- **No program-level theorem past M4.** `lower-refines` is per statement. `program-lowers` composes it
  over a file only for M4 statements (`StmtOk`, `Front.antt:1854`).
- **`lower-refines` proves linearizing only.** Its subject is a resolved tree (`r : Res`). Desugaring
  and scope resolution are proved equal to their specs and checked against Julia. They are related to a
  semantics only for M4, through `program-lowers`.
- **The documents disagree.** `docs/SPEC.md:156` says lowering "has no semantic theorem".
  `docs/PROOFS.md:12` calls the tree evaluator "the reference interpreter" and reads as if it covered the
  language. The ledger's `assuming:` text for `lower.lower-refines` names only size bounds, not `Supp` or
  the mode without bodies. `lower/README.md:179` says `Supp` "covers every form `lower` lowers", while
  `:301` says it leaves definitions out. Quick fixes 01 and 02 correct these.
- **No open issue tracks the debt.** The comment above the `⊥` clauses cites #656, which is closed.

What is *not* broken: forms that run without definitions keep up. The theorem is proved in every build,
so a change to `eval_ir` on a path that a program without definitions can reach fails the build until
`reval` matches it. The leak is `has_def`, and it widens with every feature that only exists behind a
definition: methods, closures and struct instances now; parametric types and methods (M9), and a `throw`
inside a function caught outside it (M10). Proofs about Julia *functions* (RFC 11) can't start until
`reval` runs method bodies.

## Evidence

- **What the theorem reaches, counted.** The top-level statements of `tests/conformance/run`, classed by
  their syntax (`reviews/04/coverage.jl`, so approximate):

  | Statements | Count | Share | Reached by |
  |---|---|---|---|
  | before the program's first definition | 307 | 45.8% | `lower-refines`, today |
  | after it, defining nothing and calling none of the program's functions or types | 126 | 18.8% | the bridge (item 2) |
  | `abstract type` | 14 | 2.1% | items 1 and 2 |
  | `function f end` | 1 | 0.1% | items 2 and 3 |
  | a method or a struct | 112 | 16.7% | item 8 |
  | a call of the program's functions or types | 111 | 16.5% | item 8 |

  By whole programs: 50 of 98 define nothing, the bridge adds none, items 1 and 3 add one, and the other
  47 need item 8.
- **The five gaps.** `lower/proofs/Refine.antt:4571-4576`:
  ```
  -- Definitions (#656) aren't covered: `reval` has no methods.
  Supp (suc n) c (sc.r_fn_decl f) = ⊥
  Supp (suc n) c (sc.r_type_decl t s) = ⊥
  Supp (suc n) c (sc.r_struct_decl w t s m ns ts) = ⊥
  Supp (suc n) c (sc.r_new t ns cs) = ⊥
  Supp (suc n) c (sc.r_method f w ns ts body) = ⊥
  ```
  `lower-refines` takes `Supp` as a premise. `reval` has no clause for any of them: its catch-all throws
  `Unsupported` (`lower/specs/Reval.antt:572`). They were added by #671, #766, #769 and #779.
- **#864 didn't touch them.** `= ⊥` stands 10 times in `Refine.antt` and 17 times in `Front.antt`, as at
  `4b500b9`. The text of `Refines` and of `lower-refines`' statement is identical at the two commits.
- **The two modes differ in two places.** A step uses the bodies only in `user_call`, which throws
  `Unsupported` for a program's function when there are none (`has_bodies`, `EvalIr.antt:268-285`), and in
  `define_method`'s vararg flag (`isva_at`, `:455`). `eval_ir_in` also clears the process's own `bodies`
  before the run and puts them back after (`:535-538`). So on a process without bodies the two runs are
  equal machine for machine, until one of those two steps.
- **A program's run has a fold form.** `steps` is proved equal to `foldM st-core` of `run_one`
  (`steps-foldM`, `Run.antt:164`; #900), and `foldM-append` splits a fold over `xs ++ ys`
  (`crates/rattle/facts/lemmas/Control.antt:136`). `run_program` itself still recurses, by `run_stmts`
  (`Run.antt:132`), which `run_stmts-append` relates to `steps` (`lower/lemmas/RunAt.antt`).
- **One builtin runner for all three evaluators.** `run_builtin_at` runs a builtin in any state whose
  definitions and heap a lens sees (`eval/specs/Reflect.antt:309`; #906). `eval_ir`'s `invoke` and
  `reval`'s `invoke_r` use it on a process, and the tree evaluator's `named_call` on its own state
  (`Eval.antt:260-261`), where it had a copy of its own.
- **The choice was deliberate.** #740, plan of 2026-12-23: "A program that declares a type can count as
  one with definitions (`has_def`), as a method definition does. That keeps declarations and their
  instances outside the theorem, as methods are today."
- **The ledger.** `docs/PROOFS.md:12`: "`stack.lowering` | lowering follows Julia's scope rules, and
  lowered code runs as the reference interpreter". On `main` its transitive status is `checked`, and
  `lower.lower-refines`' assumption is "the code meets its size bounds" (`lower/PROOFS.md:17`), with no
  word of `Supp` or the mode.
- **The theorem can't be imported, and can't be re-exported either.** `lower-refines` is in
  `lower/proofs/`. Only `lemmas/` are importable by other crates (`AGENTS.md:43`). `lemmas/` is
  `specs/Lemmas/`, checked with the specs (`rattle/bazel/proofs.bzl:186-190`, `rules.bzl:396`), and no
  lemma in the repository imports a `proofs/` module. So exporting the theorem means moving its proof:
  `Refine.antt` (4,978 lines), `RevalLen.antt` (363) and part of `proofs/Reval.antt`.
- **The precedent is a warning.** `proof_ledger.py --missing --since REF` lists contracts no ledger row
  cites, and presubmit prints them as warnings and goes on (`tools/shell/presubmit.sh:116`, `|| true`).
- **The experiment** (below): `r_type_decl` covered in 160 lines, measured at `7f00e9a`.

## Proposal

1. **An ADR naming the reference semantics.** Drafted: [ADR 0008](../../../adr/0008-reference-semantics/README.md).
   - The reference is `specs.run_program`: each statement lowered and run as IR, with the program's
     bodies from its first definition on. It is what runs, what the CLI's claims rest on, and what
     SPEC.md already says. It keeps that name when RFC 02 changes the machine and RFC 03 the heap.
   - `reval` is the structured form of lowered code: the tree after desugaring and scope resolution,
     run with the same choices `lower` makes. It is the device that proves linearizing correct. It must
     come to cover every form `lower` lowers, statements after definitions included.
   - **Keep the tree evaluator for now,** frozen at M4, with `program-lowers`. It is the only thing that
     relates desugaring to an independent semantics. What it checks is narrow: calls, keyword calls,
     comparison chains, `&&`, `||` and assignment (`M4Node`, `Front.antt:331-339`), with every name a
     global, so no scope rule and no loop. The one bug it found was its own (#499). Its upkeep was the
     argument for retiring it, and that is smaller since #906: builtin dispatch, where #821 and #822 each
     edited the tree evaluator's own copy, is now shared. What is left is `Front.antt` and
     `EvalFuel.antt`, 2,288 lines, which an edit to the process, to `Value` or to `reval` can reach (14 of
     #864's commits touched `Front.antt`). So keeping it is cheap while `lower` changes little, and the
     time to ask again is #795's split. If it goes, three helpers that `eval_ir` and `reval` use
     (`base_name`, `lit_value`, `kw_error`) move out of `Eval.antt`.
2. **Say where the theorems stop, now.** Three `open:` rows are drafted, each a beyond-this row in the
   form of `cli.binary-claimed`:
   - `eval.modes-agree`: the bridge (4a);
   - `lower.program-refines`: the program-level theorem (4b);
   - `lower.refines-definitions`: definitions and calls (items 1, 3 and 8 of Follow-up work).
     `stack.lowering` rests on it.

   Quick fixes 01 and 02 reword SPEC.md's sentence, `stack.lowering`'s claim, two `assuming:` texts,
   `lower/README.md:179` and `lower/specs/Reval.antt:9-10`. A third `assuming:` text needs the same words
   and isn't in quick fix 02: `lower.dot`'s (`lower/PROOFS.md:12`), which also cites `lower-refines`.
3. **A warning, not a gate.** Built: `tools/typescript/src/escapes.ts`, run by presubmit. It lists each
   clause of `Supp` with a `⊥` in it and each `has_def … = true` clause, and warns of any with no *open*
   issue cited beside it. A milestone may close with forms left out if each has its issue. The bridge
   makes `has_def` harmless, so its PR takes `has_def` off the tool's list.
4. **Reach real runs, cheaply:**
   - **(a) A bridge lemma.** A run of code that defines no method, under `eval_ir_in`, is the run under
     `eval_ir` on the same process without its bodies, whenever that run doesn't end in `Unsupported`.
     With it, `lower-refines` says what a real run does for every statement that defines nothing and calls
     none of the program's functions, wherever it stands.
   - **(b) A program-level theorem over `reval`.** From any process, `steps` over statements that
     `lower-refines` covers is the fold of `reval`'s step over them, as long as none of them ends as
     `Unsupported`. That condition is the bridge's. `Supp` covers a call of a program's function, which
     `reval` ends as `Unsupported` and `eval_ir_in` runs. Stated from any process, and joined by
     `foldM-append`, the theorem covers each stretch of such statements inside a program that also defines
     things, and a whole program when all of its statements are covered.
5. **`reval` runs method bodies, once.** It runs them as resolved trees, sharing `run_builtin`,
   `call_process` and dispatch with `eval_ir`. Do it over RFC 02's machine, whose spike already proves one
   lemma this needs: a run above any stack `k` is the same run, with `length k` more room (`move-above`,
   `s_walk-above`, `eval/lemmas/Machine.antt` on `rfc/02`). Then cover `r_method`, `r_struct_decl` and
   `r_new` with it. (`r_fn_decl` needs no call and can come with 4a.) Finish before M10.
6. **Export the theorem by moving it.** With #795's proposed split of `lower`, put the refinement in the
   new crate's `lemmas/`, not a re-export (quick fix 13, corrected). This is the export RFC 11 needs.

## Alternatives

- **Drop the refinement and rely on difftests.** This contradicts SPEC's reason for having specs, and it
  would give up what the experiment showed: a lowering bug refused by the proof.
- **Make `reval` the reference.** Rejected: a reference has to cover what runs. `reval` throws
  `Unsupported` for every definition and every call of a program's function, so each `eval_ir`-only
  feature would be a hole in the definition. `reval` is also no closer to source than the IR for the
  parts a reader finds hard: desugaring (`for`, `x.f`, keyword calls) happens before it.
- **Retire the tree evaluator now.** `program-lowers` and what it needs (`Front.antt`, 2,097 lines, and
  `EvalFuel.antt`, 191) would go, a tenth of `lower`. So would the only proof that relates desugaring to a
  semantics, for M4's forms. Proposal 4b's theorem doesn't replace it, since `reval` starts after
  desugaring and scope resolution. Difftests against Julia cover the same forms, and more.
- **A blocking gate**, as the draft proposed. A milestone couldn't close with a `⊥` form. M6 would then
  have waited on calls, since `r_new` and `r_struct_decl` define a constructor method. Every escape so
  far was chosen and written down in lower's README, so a warning that keeps them visible is enough.
- **Only the documentation fixes.** Cheapest. But RFC 11 never starts, and M10's exceptions stop at
  function boundaries in the theorem.
- **Translation validation per program** (a checker proved sound once). Its claim is weaker, about one
  run rather than every program, and SPEC.md would have to say so. For user macros, expansion *is*
  evaluation of Julia code, so there is no second semantics to validate against. It fits a fast
  expander checked against a slow definitional one (RFC 07).

## Experiment

**Run, in the review.** `r_type_decl` (`abstract type`) is covered in `lower-refines` on
`review/rfc-04`, commit `a174896`, cut from `7f00e9a`. The record is
[../reviews/04/README.md](../reviews/04/README.md).

- **Measured:**
  - 160 lines added and 14 removed, 128 without comments or blank lines. Refine +81, the `reval` spec
    +31, the executable twin `src/reval.rt` +34, `RevalLen` +6, the twin's positional proof reshaped
    (6 lines), and two functions of `eval_ir.rt` made `pub`.
  - The theorem check of `lower` took 132.1 s, against 129.8 s at the baseline, within noise.
  - Two `.dev` iterations.
  - Five planted bugs were each refused in `Refine.antt`, among them a lowering bug: `abstract type T
    end` lowered with `Core.Int64` as its supertype.
- **How:** `reval`'s clause runs `eval_ir`'s own `declare_type_v` on the process, on a machine with no
  frame (`on_process`). The semantics is written once, as Proposal 5 asks.
- **Hidden per-form costs** the draft missed: the executable twin and its proof change with every
  `reval` clause, and the twin's proof is positional, so a new arm reshapes the default arm.
- **The catch:** `abstract type` statements run under `eval_ir_in`, so this coverage reaches no real
  run until the bridge lemma (4a) exists.
- **It doesn't apply to `main` as it is.** #864 rewrote much of what it stands on (`Refine.antt`
  +138/−414 since `4b500b9`). A dry merge of the commit onto `1bde1a2` conflicts in three files:
  `specs/Reval.antt`, `proofs/Reval.antt` and `src/reval.rt`. `Refine.antt` merges as text but can't
  check, since the spike matches `fail`, which is now facts' `stop`. The port needs builds (item 1).

**Forecast, not measured.** Each figure is from the code's shape at `1bde1a2` and the measured lemmas.
The review's forecasts were made before #864.

| Piece | Review | Now | Why it changed |
|---|---|---|---|
| Port of `r_type_decl` (item 1) | 160, measured | 130–160 | `reval`'s builtins already act through `process_lens` (`Reval.antt:144-154`), so part of `on_process` is there. `declare_type_v` isn't a zoom yet, so its frame lemma stays. |
| Bridge lemma (item 2) | 100–150 | 100–150 | The runs are equal machine for machine, so nothing is stated "up to" `bodies`. But the premise that the code defines no method is new work (item 2). |
| `r_fn_decl` (item 3) | 150–250 | 100–200 | `declare_m` is now a zoom onto the process (`EvalIr.antt:337`), so its frame holds by definition. The `latestworld` step and the function's value read remain. |
| Program-level theorem (item 4) | 250–500 | 180–300 | Both sides end in *equal* processes (`Refines`), so there is no state relation to carry, as `Front.antt` has in `MatchesP`. The comparable part of `Front.antt` is its layer 7a, 113 lines (`:1851-1963`), which has no warnings and no bodies to deal with. Its layer 7c, 133 lines, relates `eval`'s run of a whole file to a run by statements, and `reval` has no such run. The figure takes item 4's conditions as premises. Proving them costs more. |
| Definitions and calls (item 8) | 1,100–1,900 | 950–1,750 | The three parts below. |
| – `reval` with bodies, dispatch, fuel, the twin | 300–400 | 300–450 | RFC 02's `s_apply` is `apply` with the body not run: the dispatch and the callee's entry, which `reval` can share. But dispatch reads the frame's world, which `RState` doesn't have, and `Agree` doesn't compare. |
| – `Refine.antt` | 500–1,000 | 500–1,000 | Moving `Refines` to RFC 02's machine cost 5 lines in its review, not a rewrite of `Sim`, and `move-above` handles the callers below a run. It doesn't handle the callee. `pass-refines` proves `cmp` and `reval` at the *same* fuel (`NodeSim n n`, `:4852`), but a body is lowered at full fuel (`body_of`, `Lower.antt:751`) and would run with what `reval` has left. So the induction needs a second index, or calls a budget of their own. |
| – the program-level invariant | 300–500 | 150–300 | Item 4 writes the fold once. What is left is the relation between the process's `bodies` and `reval`'s resolved ones, kept by each statement. |

facts has an invariant rule for folds (`keeps-foldM`), but no lemma that relates two folds step by step.
Item 4 needs one, over steps that each take some fuel. If it is written for any relation, item 8 can use
it with its invariant as the relation.

The draft's criterion ("a few hundred lines or fewer supports a gate") is met for a declaration and
missed for calls. So: declarations are cheap and can come with the bridge. Calls are the cost, and
should be done once, on the final machine.

## Decide by

- **Now:** the ADR, the ledger rows and the warning, which are drafted here, and quick fixes 01 and 02.
  Today's documents are wrong.
- **As soon as builds are allowed:** the `r_type_decl` port, and the bridge's lemma over `rfc/02`'s `s_run`.
- **Once RFC 02's `eval_ir_in` is on `main`, and before M7 closes:** the bridge lemma and the
  program-level theorem (4a, 4b), with the port landed alongside. They turn per-statement
  coverage into coverage of programs.
- **Before M10:** `reval` runs method bodies (Proposal 5), after RFC 02's machine. M10 is the limit, because a
  `throw` caught across a call is outside the theorem until calls are in.

## Open questions

Three were left to this follow-up. Each has a choice, with the other option kept.

- **Keep the tree evaluator, or retire it?** Chosen: keep it, frozen at M4, and ask again at #795's split
  (Proposal 1). The other option is to retire `program-lowers`, which saves a tenth of `lower` and gives up
  the only proof about desugaring's meaning, for M4's forms.
- **Where is the debt tracked?** Chosen: one `proof-debt` issue under M7 (#26) with a checklist: the
  bridge, the program-level theorem, declarations, and calls. All nine clauses cite it. The bridge's PR
  takes `has_def`'s four off the warning's list, and the issue closes when `Supp` has no `⊥`. The other
  option is an issue per clause, but `r_struct_decl`, `r_new` and `r_method` can only land together. Until
  the issue exists, the three `open:` rows name this RFC's own, #946.
- **Should `has_def` stay true for type declarations once the bridge exists?** Chosen: yes. Switching
  modes is what lets a call of the new name dispatch. After `abstract type A end`, `A()` gives `MethodError:
  no constructors have been defined for A` in Julia 1.14.0-rc1, and in `verne` built from `f7dff84`. With
  `has_def` false the program would stay on `eval_ir`, whose `user_call` throws `Unsupported` there
  (`EvalIr.antt:278-285`, by reading). `function f end` needs it for the same reason. And with the bridge,
  leaving `has_def` true costs no coverage.

One is new:

- **How is "defines no method" shown of lowered code?** The bridge needs it. It can be a decidable
  premise about the code, as `lower-refines`' three size bounds are. Or it can be proved from `Supp`, by
  another conjunct in `Extends`. The premise is cheaper, and a program can be checked for it. Suggested:
  start with the premise.

## Related proposals

- **RFC 02, the machine:** frames and calls as data in the spec. Items 2, 4 and 8 are stated over its
  `eval_ir_in`. Its `s_run-flat` says that its run without bodies is today's `run_from`, so
  `lower-refines` carries over, and its `Unwinds` is the naming that makes M10 cheap here.
- **RFC 03, heap and state interfaces:** `Agree` compares whole processes (`Refine.antt:103`), so `reval`
  must allocate exactly where the IR does. A call also interns its argument types' tuple into the type
  store (`apply`, `call_type`), so RFC 03's decision on interning is due before item 8. The tree
  evaluator's state holds the definitions and the heap since #801 and #821. This RFC takes that as given:
  it is frozen in the forms it runs, not free of a heap.
- **RFC 07, staged top level:** macro expansion as evaluation, where translation validation fits only a
  fast path (see Alternatives).
- **RFC 11, proofs about programs:** a program logic over `reval`, which needs `reval` to run method
  bodies (Proposal 5) and the theorem to be importable (Proposal 6). A claim about a two-statement
  program needs item 4.
- **Quick fixes 01 and 02,** corrected after the review, carry the wording of SPEC.md and of
  `stack.lowering`. Two things here meet quick fix 02: it adds the row `lower.refines-definitions`, which is
  drafted here under that name, and it opens the issue that the three rows should then name in place of
  #946.
- **Quick fix 13** (export), corrected, is Proposal 6.
- **#795** (split `lower`): its seam, `reval` with `Refine` and `Front` as `lower_reference`, is
  where Proposal 6 should put the theorem. `lower` has 20,475 lines at `1bde1a2`, against a budget of
  10,000 (`crate_size.py`), and item 8 adds an estimated 950–1,750, so the split should come first.
- **#664** (one fuel budget): RFC 02's item 3 is its fix. It changes `Refines`' fuel, so it comes before
  item 8. Item 4 needs nothing from it, since `Refines` already holds for any fuel past some `k`.
- **#346** (fuel monotonicity, open): not needed for item 4, for the same reason. Item 8 may need it.

## Would become

- ADR 0008, naming the reference semantics (drafted).
- A documentation PR: quick fixes 01 and 02, with the three ledger rows (drafted).
- The escape warning (drafted), as a tool under #829.
- One `proof-debt` issue under M7, which the nine clauses and the three rows cite.
- An issue under M7 for the bridge lemma and the program-level theorem, with the `r_type_decl` port.
- An item under RFC 02's decision for `reval` running method bodies.

## Follow-up work

The RFC is complete when the declaration spike is on current `main`, the bridge lemma and the
program-level theorem are proved with their sizes measured, and the calls forecast (item 8) is either
measured over RFC 02's machine or stated as blocked on it. Items 6 and 7 are done. The rest need builds:

| Item | Waits for | Why |
|---|---|---|
| 1. `r_type_decl` on `main` | a phase with builds | a port by hand since #864. RFC 02 changes two of the same files, in other places |
| 2. the bridge | its lemma: `rfc/02` as it is at `33601eb`. Its corollary: RFC 02's item 3, which redefines `eval_ir_in` | the lemma is about `s_run`, which is already in the specs there. Proved over today's `runner`, it would be proved twice |
| 3. `r_fn_decl` | item 1 | the same pattern |
| 4. the program-level theorem | item 2 | without it the theorem stops at the first definition; items 1 and 3 then widen what it covers |
| 5. `has_def` | nothing | settled by reading; a conformance program should pin it |
| 8. definitions and calls | items 1–4, RFC 02's machine, #664, #795 | calls proved once, in a crate that has room |

1. [ ] **Land the `r_type_decl` spike on current `main`.** Port `a174896` by hand (see Experiment for what
   conflicts): `fail` becomes `stop`, and `on_process` goes through `process_lens`. Then rerun
   `reviews/04/plants.json`, whose edits quote the spike's text and change with it.
   - Forecast: 130–160 lines, two to four `.dev` iterations.
   - **Done when:** `bazel build //crates/verne/lower` proves it, and the five plants are each refused.
2. [ ] **Prove the bridge lemma (Proposal 4a).** For code that defines no method, `eval_ir_in fuel ci p`
   is `eval_ir fuel ci (with_bodies none p)` with `p`'s bodies put back, whenever the second doesn't end
   in `Unsupported`. State it over RFC 02's `s_run`, with bodies against without, beside its `s_step-none`
   and `s_run-flat`, which have the same shape: a lemma that the steps are equal, then an induction on the
   fuel. RFC 02's machine returns out of fuel directly, so today's `exhausted` and `out_of_calls`, which
   would complicate the corollary for a thrown exception, should be gone by then **[inferred]**. The lemma
   goes in `eval/lemmas/`, the corollary (`lower-refines` under `eval_ir_in`) in `lower/proofs/`. Only the
   corollary waits for RFC 02's item 3. The same PR takes `has_def` out of `SOURCES` in `escapes.ts`.
   - Forecast: 100–150 lines.
   - **Done when:** `eval` and `lower` prove the lemma and the corollary, a planted bug is refused for
     each (the premise dropped, or the claim extended to `Unsupported` runs), the row `eval.modes-agree`
     turns to `proved`, and the RFC states the measured lines.
3. [ ] **Cover `r_fn_decl`,** as item 1 does for `abstract type`: `reval` runs `declare_m`'s step on the
   process (`EvalIr.antt:337`; `declare_stmt`, `eval/src/eval_ir.rt:669`), with the twin's arm in
   `lower/src/reval.rt` and its proof, and `Supp`'s `⊥` (`Refine.antt:4572`) removed.
   - Forecast: 100–200 lines.
   - **Done when:** `lower` proves it, a planted bug is refused for each new lemma, among them a
     lowering bug in `function f end`'s code, and the RFC states the measured lines.
4. [ ] **Prove the program-level theorem over `reval` (Proposal 4b).** First write, in `lower/specs/`,
   `reval`'s step for one statement: resolve it, run `reval` on it from the process, and end as `run_one`
   ends, with the lowering's warnings logged first. Then prove `steps` equal to the fold of that step,
   from any process and with enough fuel. It goes in a new module in `lower/proofs/`. `Supp` alone isn't
   enough. Each statement also needs:
   - an ending other than `Unsupported`, once the program has bodies (the bridge's condition);
   - `has_def` false, which `Supp` doesn't imply: a call whose callee isn't a global is covered whatever is
     in it, since both sides refuse it (`SuppCall`, `Refine.antt:4502`);
   - `Supp` and the size bounds *in the process it is reached in*, since resolving a name reads the globals
     that exist then (`run_one`, `Run.antt:127-128`). `StmtOk` avoids this only because M4's names are all
     globals;
   - a `reval` that ends in a value, a `return` or an exception. `Refines` says nothing of the other three
     flows (`:4926`). Out of fuel is a premise in `program-lowers` too. `break` and `continue` can't leave
     a top-level statement (`jump_r`, `Reval.antt:391`), but no lemma says so.

   - Forecast: 180–300 lines, with these as premises.
   - **Done when:** `lower` proves it, a planted bug is refused for each new claim, the row
     `lower.program-refines` turns to `proved`, and the RFC states the measured lines and the programs and
     statements it covers, against the counts in Evidence.
5. [x] **Answer `has_def` for declarations.** Settled by reading and two probes (Open questions): keep it
   true. No experiment is needed. What is left is a conformance program that calls a declared abstract
   type, so that the choice is pinned.
6. [x] **Draft the ADR naming the reference.** [ADR 0008](../../../adr/0008-reference-semantics/README.md),
   with its row in `adr/README.md` (drafted as 0004; renumbered when `main`'s 0002 to 0007 landed on
   2026-12-23). The three ledger rows
   are in `lower/PROOFS.md` and `eval/PROOFS.md`, and `proof_ledger.py --claim stack.lowering` reads
   `open`. In `docs/PROOFS.md` only `stack.lowering`'s "Rests on" cell changed.
7. [x] **Prototype the escape warning (Proposal 3).** `tools/typescript/src/escapes.ts`, with tests, called
   from `tools/shell/presubmit.sh` after the ledgers' check, ending in `|| true`. It reads the issue cited
   on the clause's lines or in the comment directly above, and asks GitHub for its state. A clause with `⊥`
   in only one branch is listed as leaving out part of its form. Without a network it warns only of a
   missing citation. If it finds no clause of `Supp` or `has_def` at all, it says so, since #795's split
   would move them. Its output on `main` at `1bde1a2`:
   ```
   warning: crates/verne/lower/proofs/Refine.antt:4572: `lower-refines` leaves out `r_fn_decl` (`Supp` is `⊥`): #656 is closed
   warning: crates/verne/lower/proofs/Refine.antt:4573: `lower-refines` leaves out `r_type_decl` (`Supp` is `⊥`): #656 is closed
   warning: crates/verne/lower/proofs/Refine.antt:4574: `lower-refines` leaves out `r_struct_decl` (`Supp` is `⊥`): #656 is closed
   warning: crates/verne/lower/proofs/Refine.antt:4575: `lower-refines` leaves out `r_new` (`Supp` is `⊥`): #656 is closed
   warning: crates/verne/lower/proofs/Refine.antt:4576: `lower-refines` leaves out `r_method` (`Supp` is `⊥`): #656 is closed
   warning: crates/verne/lower/specs/Desugar.antt:424: `lower-refines` leaves out `method` (`has_def` is true): no issue is cited beside it
   warning: crates/verne/lower/specs/Desugar.antt:425: `lower-refines` leaves out `fn_decl` (`has_def` is true): no issue is cited beside it
   warning: crates/verne/lower/specs/Desugar.antt:426: `lower-refines` leaves out `type_decl` (`has_def` is true): no issue is cited beside it
   warning: crates/verne/lower/specs/Desugar.antt:427: `lower-refines` leaves out `struct_decl` (`has_def` is true): no issue is cited beside it
   9 clauses leave a form out of `lower-refines`; 0 cite an open issue
   ```
   Since #975 was filed, a comment above each run of clauses cites it, and the check ends `9 cite an open
   issue`.
   It doesn't see a shape left out by a helper of `Supp`: today one, a comparison chain that ends in a
   lone operator (`Links`, `Refine.antt:1939`).
8. [ ] **`reval` runs method bodies, once (Proposal 5).** Cover `r_method`, `r_struct_decl` and `r_new`
   and calls of a program's functions over RFC 02's machine, with the program-level invariant relating
   `eval_ir_in`'s bodies to `reval`'s resolved bodies, as the relation of item 4's fold.
   - Forecast: 950–1,750 lines, in three parts (Experiment). A session or more of its own.
   - **Done when:** `Supp` has no `⊥` for a definition form, `lower` proves it with a planted bug refused
     for each new claim, the row `lower.refines-definitions` turns to `proved`, and the RFC states the
     measured lines against the forecast.

**Touches:** as built, `adr/`, `docs/PROOFS.md`, `lower/PROOFS.md`, `eval/PROOFS.md`,
`tools/typescript/src/escapes.ts` and its test, `tools/README.md` and `tools/shell/presubmit.sh`. To come:
- `lower/specs/Reval.antt`, `lower/src/reval.rt`, `lower/proofs/{Reval,RevalLen,Refine}.antt` (items 1, 3, 8);
- a new module in `eval/lemmas/` for the bridge, and one in `lower/proofs/` for item 4, with a spec
  function in `lower/specs/`; perhaps a fold lemma in `crates/rattle/facts/lemmas/StateControl.antt`;
- `eval/src/eval_ir.rt` (`declare_type_v`, `core_name` and `declare_stmt` made `pub`), `lower/README.md`.

## Review: claims checked

First checked by the review against `7f00e9a`. Rechecked on 2026-12-23 against `origin/main` `1bde1a2`, by
reading, with GitHub read-only. Line numbers are at `1bde1a2`. The last row about Julia was run on
1.14.0-rc1.

| # | Claim | Verdict | Evidence |
|---|---|---|---|
| 1 | Three semantics: `eval`, `reval`, `eval_ir`. | confirmed | `eval/specs/Eval.antt`, `lower/specs/Reval.antt`, `eval/specs/EvalIr.antt`. Since #864 the step of each is facts' `State` monad, with its own state and stop. |
| 2 | The `verne` binary runs `eval_ir`. | partly | It runs `specs.run_program` (`Run.antt:149`), which uses `eval_ir` until the first definition and `eval_ir_in` after (`:100-109`). |
| 3 | SPEC.md: "the meaning of a program is the meaning of its IR". | confirmed | `docs/SPEC.md:155-156`. |
| 4 | `lower-refines`: lowered code under `eval_ir` does what the resolved tree does under `reval`. | confirmed, narrower than it reads | `Refine.antt:4938`. Its subject is `r : Res`, so it proves linearizing only, and it is over `eval_ir`, without bodies (`Refines`, `:4922`). |
| 5 | `program-lowers` relates whole programs to the tree evaluator. | confirmed, M4 only | `Front.antt:2085`; `StmtOk` requires `M4 n x` (`:1854`; `M4`, `:348`). Every name in one is a global, so it tests no scope rule. |
| 6 | `Supp` is `⊥` for the five definition forms. | confirmed | `Refine.antt:4572-4576`. |
| 7 | …"because `reval` has no methods". | partly | That is the comment's reason (`:4571`). But `reval` has no clause for declarations either (`Reval.antt:572`), and #740 chose the exclusion on purpose (plan comment, 2026-12-23T00:58). |
| 8 | Nothing else covers definitions. | confirmed: nothing semantic | `lower.definitions` is "`run_one` is its spec" (proved), and `lower.definitions-julia` is checked by `runs_definitions` (`lower/PROOFS.md:10-11`). |
| 9 | `run_program` leaves `eval_ir` at the first definition. | confirmed | `has_def` is true for `method`, `fn_decl`, `type_decl` and `struct_decl` (`Desugar.antt:424-427`); `next_bodies none true xs = some xs` (`Run.antt:108`). |
| 10 | 24 of 70 conformance programs define something (the review, at `7f00e9a`). | corrected | 25 of 70 there by the parser, and 48 of 98 at `1bde1a2` (`reviews/04/coverage.jl`). |
| 11 | `eval_ir` and `eval_ir_in` differ only at `user_call` and `define_method`'s flag. | confirmed | `step_with` uses its runner and bodies only through `call_with`, `rhs_with` and `isva_at` (`EvalIr.antt:444-461`), and `call_with` only through `user_call`. |
| 12 | The bridge must state its ending process up to `Process.bodies` (this RFC, **[inferred]**). | wrong | `eval_ir_in` runs on `with_bodies none p` and puts the bodies back (`:535-538`, the same at `4b500b9`), and no step reads the field. |
| 13 | `stack.lowering` reads as covering the language. | confirmed | `docs/PROOFS.md:12`. It rests on `program-lowers`, not on `lower-refines`, and calls the tree evaluator "the reference interpreter". |
| 14 | SPEC.md says lowering "has no semantic theorem". | confirmed | `docs/SPEC.md:156`. |
| 15 | Nothing shows the gap. | partly | `lower/README.md:301` says that the theorem leaves definitions out, and `:179` says the opposite. |
| 16 | No open issue tracks the gap. | confirmed until 2026-12-23, evening | #656 closed on 2026-12-22. This RFC's own issue, #946, was filed during this follow-up. No open `proof-debt` issue was about it until #975, filed later that evening. |
| 17 | Only `lemmas/` are importable, and `lower/lemmas/` has only `RunAt.antt`. | confirmed | `AGENTS.md:43`; `rattle/bazel/proofs.bzl:186-190`, `rules.bzl:396`. |
| 18 | Re-export from `lemmas/`, keeping the proof in `proofs/` (quick fix 13, first text). | wrong, and corrected there | No `lemmas/` file imports a `crate.proofs` module. The proof must move. |
| 19 | "Every M8–M12 form will land in `eval_ir` first and join the `⊥` list." | wrong as a pattern | Forms reachable without definitions joined `reval` in the same PR: #802, #808, #813, #815. Only definition forms joined `⊥`: #671, #766, #769, #779. |
| 20 | The five `⊥` clauses are the whole of what is left out. | partly | Also `has_def`'s four forms (claim 9), and one shape: `Links P (op ∷ []) = ⊥` (`Refine.antt:1939`). |
| 21 | `proof_ledger.py --missing --since REF` lists uncited contracts, and presubmit warns. | confirmed | `presubmit.sh:116`, ending in `\|\| true`. |
| 22 | #804 item 3 asks for simulation lemmas parameterised by their last step. | confirmed, and merged | #809. #804 is still open for its other items. |
| 23 | `reval` can share `run_builtin`, `call_process` and dispatch with `eval_ir`. | confirmed | `invoke_r` runs `run_builtin` (`Reval.antt:153-154`), and `apply_vals` runs `apply_type_d` through `process_lens`. Dispatch is one function in `dispatch`. |
| 24 | All three evaluators share one builtin runner. | confirmed, since #906 | `run_builtin_at` (`Reflect.antt:309`), `run_builtin` (`:320`), `named_call` (`Eval.antt:260-261`). |
| 25 | The program run is `foldM st-core` of `run_one`. | partly | `steps` is, by a lemma (`steps-foldM`, `Run.antt:164`). `run_program` runs `run_stmts`, which `run_stmts-append` relates to `steps` (`RunAt.antt`). |
| 26 | Proofs about functions (RFC 11) can't start until `reval` runs method bodies. | confirmed | `value_call_r` throws `Unsupported` for any value that isn't a builtin (`Reval.antt:205-206`). |
| 27 | RFC 03 keeps processes equal across `reval` and `eval_ir`. | confirmed, as today's design | `Agree` compares whole processes (`Refine.antt:103`), the heap included. |
| 28 | `r_type_decl` closes in a few hundred lines or fewer. | confirmed, measured at `7f00e9a` | 160 added lines, 14 removed; theorem check 132.1 s against 129.8 s; five planted bugs refused (`a174896`). Not ported to `1bde1a2`. |
| 29 | The tree evaluator's upkeep argues for retiring it (the draft). | weaker now, not gone | #821 and #822 each edited its own copy of the builtin dispatch, which #906 removed. `Front.antt` still changed in 14 commits between `4b500b9` and `1bde1a2` (+92/−213). |
| 30 | `A()` after `abstract type A end` is a `MethodError`. | confirmed | Julia 1.14.0-rc1, and `verne` built from `f7dff84`: "no constructors have been defined for A". `f(2)` after `function f end` is one too. |
