# 0008: The reference semantics is `specs.run_program`

- **Status:** Proposed, 2026-12-23
- **Decided by:** the maintainer (not yet decided)
- **Proposed in:** [RFC 04](../../docs/frontier/rfcs/04-reference-semantics-and-coverage.md) (#946)

## Context

[The spec](../../docs/SPEC.md) says that Verne's specs are its definition of Julia's semantics. Three of
them evaluate Julia, and the documents don't agree on which one is the definition:

- `docs/SPEC.md` says "the meaning of a program is the meaning of its IR";
- `docs/PROOFS.md`'s `stack.lowering` says that lowered code "runs as the reference interpreter", and
  rests on a theorem about the tree evaluator, which `eval`'s ledger calls "M4's reference spec";
- `lower`'s README calls `reval` "the semantics that `lower`'s code refines".

So a reader can't tell which spec settles a disagreement, or how much of the language a theorem between
two of them covers.

## Decision

**The reference is `specs.run_program`** (`crates/verne/lower/specs/Run.antt`). A Julia program means
what `run_program` gives for it: its ending, and the process it leaves, with its trace of events. It
takes each top-level statement in turn, desugars, resolves and lowers it, and runs the code: by
`eval_ir` until the program's first definition, and by `eval_ir_in`, with the program's method bodies,
from that statement on. It is what the `verne` binary runs, and what `cli.interpret` rests on.

The other two are kept, each for what it shows about the reference:

| Spec | What it runs | What it is for |
|---|---|---|
| `specs.run_program` | a program's `Expr`, through lowering, as IR | the reference |
| `reval` (`crates/verne/lower/specs/Reval.antt`) | one statement's tree, after desugaring and scope resolution | the structured form of lowered code. `lower-refines` proves linearizing correct against it, and proofs about programs can use it where that theorem reaches |
| the tree evaluator, `eval` (`crates/verne/eval/specs/Eval.antt`) | an M4 program's `Expr`, with no lowering | an independent check of lowering from the `Expr` on, for M4's forms (`program-lowers`): calls, chains, `&&`, `||` and assignment, all names global. It is frozen there: no later form is added to it |

- **Julia settles a disagreement,** not the reference's name. Where two specs differ, the reference
  Julia says which is wrong, and the reference is corrected like any other spec.
- **A form that `run_program` runs joins `reval` in the same pull request,** or the clause that leaves
  it out of `lower-refines` cites an open issue beside it. Presubmit warns of a clause that doesn't
  (`tools/typescript/src/escapes.ts`). It is a warning, so a milestone can close with a form left out.
- **A second engine refines the reference.** A faster interpreter, a cache or compiled code is proved to
  do what `run_program` does.

## Consequences

- **The reference covers every form Verne runs,** by definition. `reval` doesn't yet: it has no clause
  for a definition, and runs no method's body.
- **A claim about a program is a claim about `run_program`.** One proved about `reval` carries over only
  where `lower-refines` reaches: today, one statement, before the program's first definition. The ledger
  says what is missing: `eval.modes-agree`, `lower.program-refines` and `lower.refines-definitions`.
- **The name stays when the machine changes.** RFC 02 changes how `eval_ir_in` runs a call, and RFC 03
  what the process holds. `run_program` is still the reference, with the new meaning.
- **The tree evaluator still costs something to keep.** Since #906 it runs builtins by the same function
  as the other two, so a new builtin needs no second copy. But `program-lowers` is 2,300 lines of
  `lower`'s proofs, and an edit to the process, to `Value` or to `reval` can reach them.

## Not decided here

- Whether to retire `program-lowers` later. Nothing else relates desugaring to a semantics, but it does
  so only for M4's forms, and tests no scope rule.
- Whether the forms left out get one issue each, or one issue with a checklist.
