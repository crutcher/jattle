# RFC 04: One reference semantics, and refinement that keeps up with the language

> **Verdict: pending review.** Brief: [../reviews/04-reference-semantics-and-coverage.md](../reviews/04-reference-semantics-and-coverage.md).

*Scratch draft, 2026-12-23, against `main` at `7f00e9a`. Not a decision. Paths without a prefix are under
`crates/verne/`; line numbers are at `7f00e9a`. Research behind it, in `docs/frontier/research/`:
proofeng (R1, P3), programs (§1, R2), heap (P3).*

## Context

Verne is Julia 1.14's core, written in Rattle (a verified language) with specs and proofs in AnTT. It has
three semantics, each an AnTT spec:

- the **tree evaluator** `eval` over parsed `Expr` (`eval/specs/Eval.antt`), the first one, for M4;
- **`reval`** over resolved code, after desugaring and scope resolution (`lower/specs/Reval.antt`);
- **`eval_ir`** over IR (`eval/specs/EvalIr.antt`), which the `verne` binary runs.

SPEC.md says "the meaning of a program is the meaning of its IR" (`docs/SPEC.md:155-156`). Two theorems
connect the three: `lower-refines` (`lower/proofs/Refine.antt:5038`) says lowered code under `eval_ir`
does what the resolved tree does under `reval`, and `program-lowers` (`lower/proofs/Front.antt:2205`)
relates whole programs to the tree evaluator. The proof ledger (`docs/PROOFS.md`, built by
`tools/python/proof_ledger.py`) records which claims are proved.

Milestones involved (`docs/SPEC.md:244-256`): **M6** types and **M7** functions and dispatch (landing
now, #740), whose definitions are the gap today, and every milestone after, M8–M12, each of which adds
forms.

## Problem

The theorems between the three semantics have stopped following the language, and nothing shows it.

- `lower-refines` covers no definitions: its premise `Supp` is `⊥` for all five definition forms
  (functions, abstract types, structs, `new` and methods), because "`reval` has no methods".
- `program-lowers` covers only M4.
- The ledger row `stack.lowering` reads as if it covered the language.
- `docs/SPEC.md:156` still says lowering "has no semantic theorem", although `lower-refines` is proved.
- The comment beside the `⊥` cases points at #656, which is closed, so no open issue tracks the gap.

Every M8–M12 form will land in `eval_ir` first, and extending `reval` and the simulation is the expensive
part, so each will tend to join the `⊥` list. Today there are five `⊥` cases. After M12 there could be
dozens, exceptions and macros among them, and lowering bugs found then are changes to shipped specs.
Proofs about Julia *functions* (RFC 11) can't start until `reval` runs method bodies.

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
  `lower-refines` (`Refine.antt:5038`) takes `Supp` as a premise. *Rechecked.* #656 ("M7 layer 4d:
  lowering function definitions") is closed. *Rechecked on GitHub, 2026-12-23.*
- **The tree-evaluator theorem is M4.** `StmtOk x = (n : ℕ) × M4 n x × …` (`lower/proofs/Front.antt:1974`)
  is `program-lowers`' premise for each statement (`Front.antt:2205`). *Rechecked.*
- **The ledger.** `docs/PROOFS.md:12`: "`stack.lowering` | lowering follows Julia's scope rules, and
  lowered code runs as the reference interpreter | composed | `lower.lower`, `lower.program-lowers`,
  `lower.julia`". Nothing in the row says what it doesn't cover. *Rechecked.*
- **SPEC.md.** `docs/SPEC.md:155-157`: "So lowering is part of the definition and has no semantic
  theorem. Its claims are structural." *Rechecked.*
- **The theorem can't be imported.** `lower-refines` is in `lower/proofs/`; `lower/lemmas/` holds only
  `RunAt.antt`, and only `lemmas/` are importable by other crates (`AGENTS.md`, Layout). *Rechecked.*
- **A gate already exists for contracts.** `tools/python/proof_ledger.py --missing --since REF` lists
  contracts no ledger row cites, added since `REF`, and presubmit warns of them
  (`proof_ledger.py:6-9`). *Rechecked.*
- **Simulation machinery is being generalised.** #804 item 3 asks for simulation lemmas parameterised by
  their last step. *Rechecked on GitHub.*

## Proposal

1. **An ADR naming the reference semantics.**
   - `eval_ir` with the heap model is *the* semantics, as SPEC.md says.
   - `reval` is the source-level presentation. It must cover every form `lower` lowers, and
     `lower-refines` ties it to `eval_ir`.
   - The tree evaluator `eval` is a historical M4 theorem, stated as such, and stays heap-free. The
     alternative is to keep it as an independent second semantics, but then it must grow with the
     language.
2. **Coverage as data.** A ledger row per form, "covered by `lower-refines`" or not.
   `tools/python/proof_ledger.py` propagates it, so that `stack.lowering` shows its weakest link, as it
   does for proof status.
3. **A gate.** A new `⊥` case in `Supp` needs a `proof-debt` issue, like the existing `--missing --since`
   gate. A milestone may close with `⊥` forms only if its epic says so.
4. **`reval` runs method bodies** as resolved trees, sharing `run_builtin`, `call_process` and dispatch
   with `eval_ir`, so each new process operation is written once. Design its call relation with RFC 02's
   stack: one stack-generic lemma, "running a body above any stack `k` returns to `k`".
5. **Export the theorem.** Re-export `lower-refines` from `lower/lemmas/` with a transfer lemma (quick
   fix 13).
6. **Fix SPEC.md:156,** and say in `docs/PROOFS.md` what `stack.lowering` covers (quick fixes 01 and 02).

## Alternatives

- **Drop the refinement and rely on difftests.** This contradicts SPEC's reason for having specs.
- **A generic simulation framework, with `Sim` lemmas parameterised by the step** (#804 item 3 starts on
  this). It is attractive, and it combines with item 4 rather than replacing it.
- **Translation validation per program** (a checker proved sound once). Cheaper per feature, with a weaker
  statement. It may be the right answer for macro expansion (RFC 07).

## Experiment

One session. Cover `r_type_decl` (`abstract type`) in `lower-refines`: it touches only `Defs`, with no
methods or new values. Add the `reval` clause and the node lemma, remove the `⊥`, and count the lines and
the check time. That gives a per-form price for the other four. Then estimate `r_method` and calls with
RFC 02's stack in mind.

**Supports the proposal:** `r_type_decl` closes in a few hundred lines or fewer, so covering all five is
milestone-sized work worth gating. **Reshapes it:** if one declaration costs thousands of lines, the
simulation framework (#804) should come first, and the gate should start as a ledger column without
blocking milestones.

## Decide by

**Now.** The ADR and the SPEC.md fix cost a page each, and the gate is cheapest while there are five `⊥`
forms. Each milestone that closes without the gate can add more, and covering them later is a second proof
campaign over specs that have shipped.

## Open questions

- Is the tree evaluator worth keeping as an independent semantics, or is it frozen at M4?
- Was leaving definitions out of `lower-refines` a deliberate deferral? The comment cites #656, which is
  closed; where should the debt be tracked?
- Should a milestone be allowed to close with `⊥` forms?

## Related proposals

- **RFC 02, the machine:** frames and calls as data in the spec; calls should enter the refinement proof
  once, over that machine, not over today's recursive `runner` and then again.
- **RFC 03, heap and state interfaces:** keeps processes *equal* across `reval` and `eval_ir`, so
  `reval` must allocate exactly where the IR does.
- **RFC 07, staged top level:** macro expansion as evaluation, where translation validation may suit
  better than a refinement proof.
- **RFC 11, proofs about programs:** a program logic over `reval`, which needs `reval` to run method
  bodies and `lower-refines` to be importable.

## Would become

An ADR (reference semantics), a T2 issue (the coverage ledger and gate), a `proof-debt` issue per `⊥`
form under M6/M7, and the one-line SPEC.md fix (quick fix 01), which can land at once.
