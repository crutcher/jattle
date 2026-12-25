> **Research report, stream "proofeng".** Written 2026-12-23 by a Sonnet research agent, read-only against `main` at `7f00e9a`, and kept as written. Claims marked **[memory]** or **[inferred]** were not checked. The proposals in `../rfcs/` say which claims were rechecked. Paths into the agent's scratch folder now live under `probes/proofeng/`, scripts only: large outputs and downloaded papers were left out.

# Verne proof engineering at scale: churn, abstraction barriers, and the milestones ahead

Claims are marked as in #344. Unmarked: read in the source, page or paper cited. **[memory]**: from my own knowledge, not reopened. **[inferred]**: my conclusion. Line counts are raw lines (`.rt`, `.antt`), at commit 7f00e9a. No builds were run, so there are no new reproof timings.

## 0. Answer first

1. The largest risk is not ripple cost. It is that **the cross-evaluator theorems have stopped following the language.** Lowering's refinement proof defines `Supp … = ⊥` for all five definition forms (`crates/verne/lower/proofs/Refine.antt:4712-4716`), and the theorem against the tree evaluator covers only M4 (`Front.antt:1974`, `StmtOk = M4 …`). I found no open issue that tracks this.
2. **Verne has almost no abstraction barriers**, although AnTT is opaque by default. In `crates/verne/*/specs`: 1,758 `abbrev pub`, 77 `unfoldable pub`, 6 plain `pub`. The Rattle skill recommends exactly this (`rattle/skills/rattle/SKILL.md`, "Write `abbrev pub`").
3. **The evaluator's `Machine` holds one frame.** Caller frames live only in the spec's recursion (`runner`, `EvalIr.antt:499-501`). M8's roots and M10's handlers both want to see them.
4. State changes have been cheap so far, but history is five days long (2026-12-18 to 22) and the cheapness is partly because new features are outside the refinement proofs **[inferred]**. Do not extrapolate from it.

## 1. Where Verne stands

### 1.1 Size and ratios

| crate | code | specs | proofs+lemmas | proofs/code |
|---|---|---|---|---|
| lower | 6,791 | 2,401 | 10,899 | 1.6 |
| syntax | 9,011 | 4,462 | 4,875 | 0.5 |
| types | 4,976 | 2,196 | 6,537 | 1.3 |
| eval | 6,947 | 2,641 | 2,853 | 0.4 |
| lexer | 3,341 | 1,241 | 3,619 | 1.1 |
| base | 1,241 | 621 | 1,400 | 1.1 |

Over time (all of `crates/`, end of day):

| day | code | specs | proofs | (specs+proofs)/code |
|---|---|---|---|---|
| 12-19 | 17,578 | 5,793 | 9,409 | 0.86 |
| 12-20 | 30,032 | 10,170 | 17,090 | 0.91 |
| 12-21 | 42,361 | 14,051 | 36,677 | 1.20 |
| 12-22 | 49,305 | 16,854 | 40,319 | 1.16 |

`crate_size.py` warns on four crates: lower 20,092, syntax 18,348, types 13,709, eval 12,441 (#795, #239). The only timings on record are in #143: before the lexer split, `syntax` at 21k lines reproved in 49 s; after it, lexer 8 s and syntax 39 s. The budget is 30 s (AGENTS.md). A full presubmit takes 20-25 minutes (#794). `lower`, the crate with the hardest proofs, has no recorded edit time.

### 1.2 Churn when state changed

Lines added plus deleted. "proof-del" is deleted proof lines, the best proxy for rework.

| change | files | code | specs | proofs | proof-del |
|---|---|---|---|---|---|
| 692023e `eval_ir` with a process and trace (#336/#367) | 14 | 834 | 339 | 164 | 2 |
| a268da2 tree evaluator records events (#367) | 9 | 58 | 39 | 61 | 36 |
| 8572e15 warnings become log events | 8 | 93 | 43 | 53 | 13 |
| e663ae6 declare/define, `latestworld` (#654) | 13 | 339 | 207 | 132 | 2 |
| 8b4e31f definitions lowered, with bodies (#656) | 19 | 309 | 226 | 301 | 102 |
| bd629e2 definitions with no bodies | 13 | 124 | 81 | 147 | 58 |
| 0844e81 calls of Main's globals (#698) | 12 | 135 | 89 | 137 | 85 |
| 8a1ffaf types become values (`Value` gains a constructor) | 22 | 168 | 128 | 123 | 19 |
| 69dbc6b struct declarations (#740 2a) | 32 | 442 | 207 | 120 | 6 |
| d156194 default constructors (2b-ii) | 29 | 303 | 175 | 55 | 11 |
| 6ed2dfc tree state gains `defs` (3a-i) | 4 | 27 | 17 | 19 | 8 |
| 087f6c5 one `run_builtin` (3a-ii) | 17 | 78 | 77 | 145 | 46 |

Typical state change: 10-30 files, 50-300 proof lines, mostly in `eval` and `lower`. All proofs ever written or rewritten: about 54k lines of churn against about 40k standing. The most churned proof files are `Refine.antt` (8,240 lines of churn, 56 commits) and the four crates' `Invariants.antt`.

### 1.3 Fan-in

From `from/use Rattle.*` lines in all `.antt` files. "Downstream proof lines" sums whole proof and lemma modules that import the module directly or transitively. It bounds what *can* be affected, not what breaks.

| module | direct importers | transitive | downstream proof lines |
|---|---|---|---|
| lexer.types | 37 | 110 | 24,054 |
| types.types | 44 | 90 | 21,513 |
| lexer.specs.Lex | 38 | 77 | 20,626 |
| syntax.types | 47 | 72 | 19,272 |
| base.specs (`Value`, `Outcome`, `Exception`) | 45 | 78 | 18,195 |
| ir.specs | 26 | 55 | 14,851 |
| eval.specs.Builtins | 14 | 45 | 14,735 |
| ast.specs | 25 | 46 | 14,230 |
| eval.specs.Process | 18 | 40 | 13,642 |
| eval.specs.Eval | 11 | 35 | 13,483 |
| eval.specs.EvalIr | 10 | 26 | 12,014 |

`base.specs` and `ir.specs` are the two modules every milestone ahead edits: new `Value` constructors and exceptions in one, new statements in the other.

### 1.4 The state types

There are three evaluator states, not one:

- `eval`'s `State {globals, trace, defs}` (`eval/specs/Eval.antt:51`), the tree evaluator.
- `reval`'s `RState {locals, process}` (`lower/specs/Reval.antt:48`).
- `eval_ir`'s `Machine {frame, process, world}` (`eval/specs/EvalIr.antt:49`).

`Process {globals, trace, defs, bodies}` and `Defs {store, decls, table, world}` sit under the last two (`Process.antt:62-80`). The relations between states are `Matches` (`Front.antt:74`, three projection equalities) and `Agree` (`Refine.antt:100`). `Refine.antt` mentions `Machine` on 262 lines and `Frame` on 126; `Front.antt` mentions `State` on 129.

Good seams that already exist:
- `MS S A = S → Step A × S` is generic in the state (`Monad.antt`, from #347).
- `run_builtin` is the single door from all evaluators to process-touching builtins (`Reflect.antt:67`, #740 3a-ii).
- `cli/specs/Lib.antt:89` already layers with `unfoldable` plus one equation per layer in `proofs/Run.antt`.
- `types/lemmas/Stable.antt` proves membership stable under store growth (`Prefix`, `member-ext`, `mem-ext`): a worked monotonicity interface.

### 1.5 What AnTT and Rattle support today

From `rattle/antt/docs/primer-language.md` §4.11 and `rattle/docs/REFERENCE.md:180`:
- A definition is **shut by default**, even in its own file. `unfolding f` opens it in one proof.
- Only the declaring module and its children may unfold it, unless it is `unfoldable pub` (opt-in per proof) or `abbrev pub` (always open).
- A crate's Rattle clauses can use a shut spec function; a hand proof can `unfolding` it if it is `unfoldable`.
- Records and `⦃ ⦄` instances give records of operations with law fields; `mod _ (x : T) where` gives parameterized sections (`skills/antt/SKILL.md`).
- `record s { hi = … }` update syntax exists (used 79 times in Verne). `Process.antt` and `Eval.antt` still rebuild whole records by hand in about 11 lines.
- How `runner` is opaque: it is just `unfoldable pub`, so no tactic opens it without an `unfolding` line.

The limit, from Verne's own experience (`docs/PITFALLS.md`, "A quantified clause on every function weighs on the tactic"): making `keeps` `unfoldable` with its steps as rules left 249 goals, because the tactic did not discharge the rules' side conditions. So opacity is supported, but it is only cheap when the interface lemmas are unconditional or easy to fire **[inferred]**.

Not verified: whether a change to a shut body in one crate lets Bazel skip rechecking dependents, and whether Rattle code can be verified against a spec that is parameterized by a record.

## 2. The frontier

**seL4 cost of change** (Klein et al., TOCS 2014, §7.4):
- Local optimisations: reproof roughly proportional to the change.
- A small independent feature: under 0.25 person-months.
- A large cross-cutting feature (interrupts, page tables, address spaces; 37% more code, 12% modified): 1.5-2 person-years, about 32% of the verification effort to that date. "Only minor adjustments of existing invariants, but … a considerable number of new invariants", which "have to be preserved over the whole kernel API".
- Reply capabilities, under 5% of code but conceptually cross-cutting: about 1 person-year, 17% of the original proof effort.

The lesson for Verne: cost follows the **invariants a feature adds or breaks**, not its code size. A heap adds one that every evaluator function must preserve.

**Proof size.** Matichuk et al. (ICSE 2015) report a quadratic relationship between the size of a formal statement and the size of its proof, over seL4 and the two largest AFP entries (abstract, via search and Ringer's survey; full text not read). Effect for Verne: `Sim` (`Refine.antt:143-155`) is a large statement that every node lemma proves; each new outcome kind or invariant conjunct grows it **[inferred]**.

**Information hiding.** Woos et al. (Raft in Coq, CPP 2016), Recommendation 1: hide definitions of functions and types behind interfaces and expose only lemmas. They observe that systems exposing all definitions tend to "freeze" once verified. They also report that interface lemma sets cannot be complete up front, and that adding lemmas is cheap because it breaks no client. Ringer et al., *QED at Large* (2019), records the same.

**Layers.** CertiKOS (Gu et al., POPL 2015) builds 37 layers; higher layers see only a lower layer's abstract state and primitive specifications. Extending a lower layer still required lifting new primitives through the layers above, "only" their specifications; variant kernels took half a person-month each, and removing features was easy because dependencies were minimal. seL4 gets a similar separation from two refinements: an implementation-only fast path was reproved almost wholly in the lower one.

**Memory models.** CompCert specifies memory abstractly (operations plus load/store/alloc laws) and proves a concrete implementation satisfies it; compiler passes use the laws (Leroy and Blazy, JAR 2008). That is what let CompCert replace the model with version 2 **[memory]**.

**Functional big-step with a clock** (Owens et al., ESOP 2016; CakeML) is the style Verne uses. CakeML keeps each intermediate language's state a record with refs and clock, and relates adjacent languages by one state relation per pass **[memory]**. Clock monotonicity is a standing lemma there; Verne's is still open (#346).

**Lean's module system** is the closest live precedent: definition bodies are private unless `@[expose]`d, so edits to non-exposed material do not rebuild dependents. Mathlib adopted it in November 2025 by first exposing everything, then removing the annotations; a maintainer reported RAM for building falling 48% (Zulip and Lean reference; anecdotal). Retrofitting is possible but is a library-wide campaign.

**Proof repair.** Ringer's Pumpkin Pi repairs proofs across type equivalences in Coq. It does not apply to AnTT, and adding a heap or handlers is not an equivalence **[inferred]**. Do not count on repair tools.

**Modular semantics.** Interaction trees give effects as events with separate handlers; extensions such as guarded interaction trees were needed for higher-order effects. Verne's event trace is already event-shaped. Rewriting on ITrees needs coinduction and buys little here **[inferred]**. I found no literature result that makes adding a heap or exceptions free.

## 3. Far-out risks, ranked

### R1. Refinement coverage silently shrinking (bites now, M7 onward)
- **What goes wrong.** Lowering is proved correct against `reval` and the tree evaluator only for forms `reval` supports. Definitions, type and struct declarations, `new` and methods are `⊥` in `Supp`. For them the guarantee is "`run_one` equals its spec, and difftests agree with Julia" (`lower/PROOFS.md`, `lower.definitions*`). Every M8-M12 form is likely to join the `⊥` list, since extending `reval`, `eval` and the simulation is the expensive part. `lower/README.md:295-297` says so in prose; the top-level claim `stack.lowering` ("lowered code runs as the reference interpreter") reads as if it covered the language.
- **Why late is expensive.** Each uncovered feature is a node lemma plus, for methods, a call-stack relation between `reval` and `Machine`. Retrofitting ten features at once is a second proof project; and lowering bugs found then are changes to shipped specs.
- **Decision that matters.** Which semantics is the reference. SPEC.md says `specs.eval` is over IR and the heap model, which makes the tree evaluator a lowering-correctness device. `eval` (359 lines of spec) is frozen near M4 while `EvalIr` grows.
- **Now vs late.** Now: five `⊥` cases. After M12: **[inferred]** dozens, with exceptions and macros among them.
- **Confidence.** High on the facts; medium that it is unintended.

### R2. No abstraction barriers (bites at M8, then every milestone)
- **What goes wrong.** Proofs reason by unfolding records and list operations. `find`, `assign`, `define_const`, `set_defs`, `emit` are all `abbrev` (`Process.antt`). Changing `globals` from a list to a per-module map (M11), or `store` to a heap, changes what every downstream proof sees. It also slows tactics as terms unfold, and the 50M-step limit is per declaration (primer, slow-checks).
- **Bites at.** M8 (heap), M11 (modules: `global main n` and similar appear on 124 lines of specs and proofs).
- **Decision.** The convention in the Rattle skill, followed by default for every new spec.
- **Now vs late.** Cost of hiding a definition scales with the number of proofs that rely on its body: today about 40k proof lines; at 300k-500k total it is mathlib's retrofit campaign.
- **Confidence.** High that barriers are absent; medium that `unfoldable` behaves well with Rattle's default tactics (the `keeps` counter-example).

### R3. One frame in `Machine` (bites at M8, then M10)
- **What goes wrong.** `call_with`/`runner` run a callee in a fresh machine and return to the caller by spec recursion. A collector inside a callee cannot name the caller's slots and statement values as roots. #27 lists "interpreter frames" as roots; the spec has no object holding them. M10 handlers then need to unwind through the same recursion, and `StackOverflowError` is already a depth counter.
- **Options.** (a) An explicit `callers : List Frame` in `Machine`, as CEK-style machines do **[memory]**. (b) Keep recursion and pass an abstract root set down, proving a frame property: a run never changes objects reachable only from the extra roots. (c) Collect only between top-level statements: simple, but a long loop never collects.
- **Also.** Collect only at statement boundaries, where every live value is in a slot or statement value. Argument lists built mid-statement (`traverse`) are otherwise unrooted **[inferred]**.
- **Cost late.** An explicit stack rewrites `walk`, `Sim`, `invoke-sim`, `call-walks` in a `Refine.antt` that is 5,078 lines today.
- **Confidence.** High on the spec shape; medium on which option wins.

### R4. Values stop being self-contained (M8, M10)
- `call_full : List ℕ → List Value → Outcome` (`Builtins.antt:846`) is pure. Mutable arrays and structs make `show`, `getindex`, `push!` and structural operations read or write the heap. `===` stays handle equality; printing does not. Route builtins through `run_builtin`'s state-passing shape now, while `call_full` has few callers (6 textual uses).
- `Value` has 10 constructors (`base/specs/Lib.antt:26-39`). #681 (closed) removed the quadratic clause growth: `base/proofs/Impls.antt` now has one symmetry clause per constructor plus a catch-all. New constructors still shift position-sensitive `match` arms and enumerations in eval (`fn_value`, `fn_of`, `fn_decl`, as #681 lists). M8-M12 plausibly add 6-8 (handle kinds, string, char, symbol, closure, module, expression) **[inferred]**.
- The types store is append-only and its lemmas rest on that (`Prefix`). An object heap with mutation and collection is not prefix-monotone. Keep the two stores separate and do not copy the `Prefix` pattern onto the heap **[inferred]**.
- **Confidence.** High.

### R5. Exceptions change the simulation's shape (M10)
- `Sim lin … (rv.threw y)` says the run **ends**: `walk … ≡ ended (finished (thrown y))` (`Refine.antt:149`). With `try`, a throw transfers control to a handler, as `break` does (`Jumped`, lines 151-152). `Refine.antt` has 65 `threw` lines and 22 explicit `ended (finished (thrown …` conclusions; `Front.antt`'s `OutRel` needs the same change.
- **Cheap fix now.** Name the conclusion: `Unwinds lin handlers j m y s'`, defined today as "ends with `y`". Make node lemmas propagate it through a few lemmas instead of restating `ended …`. At M10 only its definition and those lemmas change.
- **Confidence.** High that the clause changes; medium on the saving.

### R6. Toolchain pin moves (any time)
- `rattle` has one commit ("Initial release"); the pin has never moved. `verne/*/proofs` refer to 590 distinct generated goal names (`…-goal`), which TOOLCHAIN.md warns a new compiler can rename. Tactic strength and step counts can also shift.
- **Fix now.** Keep generated-name proofs thin: one line that calls a lemma with a Verne-chosen name and statement. Then a rename touches one line. Record step counts (`antt report` gives per-declaration steps) so declarations near the 50M limit are known before a move.
- **Confidence.** Medium: size of the first move is unknown.

### R7. Crate size and reproof at 300k-500k lines
- An edit rechecks its crate's theorems as one step (#143). `lower` is at twice the budget. Splitting by layer helps only if the importers depend on a narrow interface; with all-`abbrev` specs, a change to a lower crate's spec still dirties everything above **[inferred]**. Module names follow Bazel targets (#778), so each split rewrites import lines.
- Split `lower_reference` (reval, `Refine`, `Front`) first, as #795 suggests: it is the bulk of lower's proofs and no runtime code needs it.
- **Confidence.** Medium; needs `crate_size.py --time`.

### R8. Findability, readability and the agent workflow
- `lemmas.py` searches by symbols; duplicate narrower lemmas are a known defect class (#709, #711, #712). `lower/proofs` cannot be imported by other crates, so shared facts migrate to `lemmas/` by hand.
- The maintainer-facing trust story is the specs. 15k lines of verne specs today; `syntax/specs/Parse.antt` alone is over 2,700. At 5x, "a reader reads the contract and the spec" (SPEC.md) stops being practical unless each crate has a small top-level statement over shut layers **[inferred]**.
- Agents copy the nearest example. The convention in force is what will be written 10,000 more times, so a convention change is worth more than any one refactor **[inferred]**.

## 4. Proposals

### P1. Interfaces for the interpreter's state: opaque operations with laws

**Problem.** R2 and R4. Every milestone ahead changes `Process`, `Defs`, `Frame` or `Value`, and proofs depend on their representations.

**Proposal.**
1. A rule for new specs: **data a later milestone will re-represent is `unfoldable pub` with lemmas; `abbrev` is for functions whose clauses are the specification** (evaluator step functions, lowering). Candidates: bindings (`find`, `assign`, `define_const`, `held`), trace (`emit`, `printed`), definitions, frames (`put_slot`, `put_value`, `read`), and the whole heap from its first line.
2. Each group gets a laws module, CompCert style: get-after-set same and other, preservation of unrelated components, monotonicity of the trace.
3. State the heap as a record of operations with law fields (`alloc`, `load`, `store`, `reachable`, `collect`), with the list model as an instance. Evaluator proofs take the laws, never the model.
4. State relations (`Matches`, `Agree`) become records with named fields and per-operation preservation lemmas, so adding a component adds a field and a few lemmas, not an edit at each construction (#804 item 4).
5. Keep step functions transparent. Shutting them would break the proofs that compute with them.

**Alternatives.** (a) Leave as is and pay per change: fine up to about today's size; seL4's data says cross-cutting changes do not stay proportional. (b) Full CertiKOS layering with contextual refinement: far more machinery than a single interpreter needs. (c) Parameterize the evaluator over an abstract effect signature (ITree style): large rewrite, coinduction, little gain here. (d) Make everything opaque: the `keeps` experience says this hurts tactics.

**Cost now.** One module's worth of lemmas and the proofs it breaks, per group. Unknown until the spike; `Process` has 18 direct importers.

**Saves later.** A representation change touches the laws module's proofs and nothing else, for M8 (store), M11 (module-qualified bindings), M10 (trace and logging).

**First step (one session).** On a scratch branch, make `find`, `assign`, `define_const`, `set_globals` `unfoldable`, add the laws the errors ask for, and build `eval` and `lower`. Record: number of failing goals, lines needed to fix, step counts before and after. Then, as the control, add a dummy field to `Process` on both branches and compare changed lines. Success: the second number drops sharply and the first is under a few hundred lines. If the tactic cannot use the laws, file it `upstream-rattle` with the minimal case.

**Open questions.** Is a shut spec acceptable for review, given that reviewers read definitions either way? Should the rule go in AGENTS.md, overriding the Rattle skill's `abbrev pub`?

### P2. Before M8: decide frames, roots, safepoints and unwinding together

**Problem.** R3 and R5. GC, handlers and macro execution during lowering (M12, which makes lowering depend on evaluation and state) all need the dynamic context to be a value.

**Proposal.**
1. Write `docs/design/heap-and-stack.md` before #27's first layer.
2. Prefer: `Machine` gains an explicit list of suspended frames (even if `run` still recurses, the spec threads it), collection happens only at statement boundaries, and the theorem for GC is that collection is invisible: a stutter step preserving the observable relation. Builtin and node proofs then never mention the collector.
3. Introduce `Unwinds` (R5) now, while it means "ends".
4. For M12, give lowering an abstract "expand" parameter (a function with stated laws) instead of a dependency on `eval`, so `lower`'s proofs do not import the evaluator state. `lower` already depends on `eval` in Bazel, so the cycle risk is in the design, not the build **[inferred]**.

**Alternatives.** Root set passed down the recursion with a frame lemma (smaller diff, subtler invariant); reference counting (changes observable finalization little but breaks on cycles); no collector until much later (M8's claim in SPEC.md requires one).

**Cost now.** A design document and a spike; the explicit stack touches `call_with`, `user_call`, `walk` and `invoke-sim`.

**Saves later.** Avoids redoing M8's proofs at M10, and the `Refine` rewrite at twice its present size.

**First step.** Spec-only spike: add `callers : List Frame` to `Machine` and thread it through `call_with`; count failing goals in `eval` and `lower`. Separately, replace one node lemma's thrown branch with `Unwinds` and measure.

**Open questions.** Must the collector run inside long top-level loops in M8's first version? Are finalizers ruled out for good (that is what makes GC a stutter step)?

### P3. Keep the semantics whole: a reference semantics decision and a coverage gate

**Problem.** R1.

**Proposal.**
1. Decide, in an ADR, which semantics each claim is against. Recommended: `eval_ir` with the heap model is the reference (as SPEC.md says); `reval` is the lowering reference and **must cover every form**; the tree evaluator stays as a historical M4 theorem, stated as such, unless the maintainer wants an independent semantics, in which case it must be extended too.
2. Make coverage visible: a ledger row per form, "covered by `lower-refines`" or "not", and `proof_ledger.py` propagating that to `stack.lowering`. Today the weakest link does not show.
3. A gate like the `ensures` gate (`--missing --since`): a new `⊥` case in `Supp` needs a `proof-debt` issue.
4. Extend `reval` with a method table by running method bodies as resolved trees, sharing `run_builtin`, `call_process` and dispatch with `eval_ir`, so new process operations are written once.

**Alternatives.** Drop the refinement and rely on difftests (contradicts SPEC.md's purpose); prove the linearizer correct against its input with a generic simulation framework (**[inferred]** attractive if written as `Sim` lemmas parameterized by the step, as #804 item 3 starts); translation validation per program instead of a once-and-for-all proof (a checker proved sound once; cheaper per feature, weaker statement) **[memory]**.

**Cost now.** Five forms. Later, per feature, one `reval` clause and one node lemma.

**Saves later.** Avoids discovering at M11 that "lowering is verified" means M4.

**First step.** Cover `r_type_decl` (abstract type): it touches only `Defs`, with no methods or new values. Add the `reval` clause, the node lemma, remove the `⊥`, and count lines. That gives a per-form price for the other four.

**Open questions.** Is the tree evaluator worth keeping? Should a milestone be allowed to close with `⊥` forms?

### Smaller items worth issues
- Thin-wrapper rule for generated goal proofs, and a step-count report before any pin move (R6).
- Use record update syntax in `Process.antt` and `Eval.antt`.
- State-passing shape for `call_full` before M8 (R4).
- Ask upstream: does a change to a shut definition skip dependents' rechecks; can rules with side conditions fire in the default tactic; can a crate be verified against a record-parameterized spec.

## 5. What I could not verify
- No reproof or build timings (builds were out of scope). The fan-in column overstates actual breakage.
- Whether `unfoldable` specs work smoothly with Rattle's generated goals at Verne's scale: only the `keeps` anecdote and the `cli` and `runner` precedents.
- Churn rows are per commit; a PR's work may span several commits, and lines are not effort.
- Matichuk et al.'s paper was not read in full. CompCert version 2, CakeML's state relations and CEK practice are from memory.
- Whether the refinement gap is a deliberate deferral known to the maintainer.

## Sources
- Verne: `docs/SPEC.md`, `AGENTS.md`, `docs/PITFALLS.md`, `docs/TOOLCHAIN.md`, `docs/CRATES.md`, `crates/verne/{eval,lower,types,base,cli}`; issues #27, #29, #30, #31, #101, #143, #241, #344, #681, #794, #795, #804.
- Rattle: `skills/antt/SKILL.md`, `skills/rattle/SKILL.md`, `antt/docs/primer-language.md` §4.11, `antt/docs/slow-checks.md`, `rattle/docs/REFERENCE.md`.
- Klein et al., "Comprehensive Formal Verification of an OS Microkernel", TOCS 32(1), 2014: https://trustworthy.systems/publications/nicta_full_text/7371.pdf
- Matichuk et al., ICSE 2015, DOI 10.1109/ICSE.2015.85: https://trustworthy.systems/publications/nictaabstracts/Matichuk_MAJKS_15.abstract
- Ringer et al., "QED at Large", 2019: https://arxiv.org/pdf/2003.06458
- Woos et al., "Planning for Change…", CPP 2016: https://homes.cs.washington.edu/~mernst/pubs/raft-proof-cpp2016.pdf
- Gu et al., "Deep Specifications and Certified Abstraction Layers", POPL 2015: https://www.cs.columbia.edu/~rgu/publications/popl15-gu.pdf
- Ringer et al., "Proof Repair across Type Equivalences", PLDI 2021: https://arxiv.org/pdf/2010.00774
- Leroy and Blazy, JAR 2008 (seen through search summaries): https://dx.doi.org/10.1007/s10817-008-9099-0
- Owens et al., "Functional Big-step Semantics", ESOP 2016: https://www.cl.cam.ac.uk/~mom22/esop16.pdf
- Lean module system: https://lean-lang.org/doc/reference/latest/The-Module-System/Visibility and https://leanprover-community.github.io/archive/stream/287929-mathlib4/topic/Mathlib.20has.20moved.20to.20the.20new.20module.20system.html
- Frumin, Timany, Birkedal, "Modular Denotational Semantics for Effects with Guarded Interaction Trees", POPL 2024: https://doi.org/10.1145/3632854
