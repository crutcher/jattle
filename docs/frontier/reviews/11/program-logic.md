# Which program logic fits Verne

For [RFC 11](../../rfcs/11-proofs-about-programs.md). 2026-12-23. Verne read at `1bde1a2`; `Reval` is
`crates/verne/lower/specs/Reval.antt` and `Refine` is `crates/verne/lower/proofs/Refine.antt`.

**How it was made.** Two views were written without seeing each other, the second from the question alone. They
recommend the same logic, and where they differed the better argument was taken. The core rules were then
checked in AnTT on a toy interpreter of `reval`'s shape, [Logic.antt](Logic.antt). Nothing here was checked on
`reval` itself, since this phase ran no builds.

## Recommendation

**A Hoare logic over `reval`, defined inside AnTT, with one triple for partial and total correctness, and a fuel
bound that is part of the triple.** One rule for each form of the resolved tree. State that must not change is
handled first by plain "what changed" relations, like #864's `Keeps`. A separating conjunction comes later, when
linked mutable data needs it. Iris, VST and Gillian are the wrong foundation here.

Reasons, in order of weight:

1. **It needs nothing that AnTT lacks.** `reval` is an ordinary total function, so a triple is a statement about
   its result, and each rule is an ordinary lemma. There is nothing new to trust and no second description of
   Julia.
2. **Its rules for `x; y` and `while` need no fuel monotonicity** (#346). *Measured*, on the toy.
3. **Its results carry over to `eval_ir`** through `lower-refines`, which speaks about `reval`.
4. **Julia's hard parts don't call for more.** A function value names a declaration, and its code is in the
   method table (`base/specs/Lib.antt:42`, `eval/specs/Process.antt:66-90`). `reval` has one answer for each
   start, and one thread.
5. **The demonstrator already works this way.** Its loop is one induction over `while_r`, and the step to
   `eval_ir` is one `subst`.

**Against it:** invariants are written by hand, there is no SMT solver behind it (only `grind` and `omega`), and
proofs are about resolved trees, so a local is a number, not a name.

**What would change the recommendation:** tasks or threads as a goal; closures that hide state behind an
interface as a goal; an answer of `reval` that isn't determined by its start; or an SMT bridge for AnTT.

## The triple

From [Logic.antt](Logic.antt), with `run` for `reval`:

```antt
T m K P r V H = (f : ℕ) → Room m K f → (s : S) → P s → Ok m V H (run f r s)
```

"From any state with `P`, at every fuel with room, the run ends as `V` says, if with a value, and as `H` says,
if it stops otherwise."

- **Total:** there is room when `K ≤ f`, and running out of fuel isn't allowed.
- **Partial:** there is always room, and running out is allowed.
- **`H` covers** a thrown exception, `break`, `continue` and `return`. They are data in `reval` (`Stop`,
  `Reval:49-54`), so they need no special rules. `H` should refuse `unsupported` by default: it is Verne's
  limit, not Julia's behaviour.

**The bound has to be visible.** RFC 11's first form was "there is a `k` such that every fuel from `k` on gives
this answer". Its rules compose. But `lower-refines` runs `reval` at one fuel, `lw.fuel` = 2^60
(`lower/specs/Lower.antt:728`, `Refine:4938-4942`), and the claim doesn't say whether its `k` is below that.
Each use has to open the proof and read the bound out, which AnTT allows (tried on the toy) and which breaks
when the proof changes. With `K` in the triple, the condition is `K ≤ 2^60`. That is where the demonstrator's `n
< 2^59` comes from.

**Why monotonicity isn't needed.** `reval`'s fuel limits depth. It isn't used up from left to right, so both
halves of `x; y` run at the same fuel, and so do a loop's condition, its body and every later turn. Only the
count of turns goes down. **If `reval` were changed to use fuel up in order, this would be lost.** RFC 04's
Proposal 5 should keep it.

| Lemma, *measured* in [Logic.antt](Logic.antt) | Says |
|---|---|
| `t-seq` | With both parts at `K`, `x; y` at `K + 1`. Both modes |
| `t-while` | With the parts at `K`, and fewer than `K` turns, the loop at `K + 1`. Both modes. The bound is the larger of the two, not their product |
| `countdown-ends` | The rule used: a loop that counts down from `n` ends at 0 |
| `forever-anything` | The rule used: `while true; end` satisfies any partial claim, even a false one |

The file is 151 lines without comments and blank lines: 31 declarations, accepted with no cache, no holes and no
axioms. Eight planted errors were refused: a turn count off by one; `continue` that skips the invariant; `x; y`
at its parts' bound; running out refused in a partial triple; a turn that doesn't have fewer left; the wrong
middle condition; a countdown that ends at 1; and `while true` claimed total. *Not covered:* `for`, calls,
several arguments, `catch`, the heap, and `RCtx`, the context that `reval` passes down.

**The toy copies Verne's `while`, with its bug.** A `break` in the condition leaves the loop as a `break`, as in
`while_r` ([loop-conditions.md](loop-conditions.md)), and `t-while` hands it to the outer `H`. When Verne is
fixed, the rule changes in that one place: a `break` from the condition must meet the loop's own ending.

**When fuel monotonicity is needed.**

- **For `reval`:** to turn one computed run into a triple; to go from a total triple to a partial one; and for
  triples that say "at some fuel". It is worth having (*forecast* 200–350 lines), but nothing waits for it.
- **For `eval_ir`** (#346)**: to say anything about the binary.** `Refines` says "for some `k`, and every fuel
  past it", and the binary gives each statement 1,000,000 steps (`cli/specs/Lib.antt:74-75`). With monotonicity,
  the same claim holds at every fuel, or the run is out of fuel. *Measured:* the demonstrator's loop prints at
  `n = 50,000`, and runs out at `n = 90,000`.

## Partial or total?

**Both are wanted, and total is the default.** `forever-anything` shows how little a partial triple says. But
the README's collatz, whose end nobody has proved, can only have a partial one.

**A partial triple doesn't yet say anything about `eval_ir`.** What people expect is "*if* the program finishes,
the answer is right". Through `lower-refines` it says only "`reval` ran out at 2^60, or `eval_ir` finishes
well", since the theorem claims nothing when `reval` runs out (`Refine:158`, `:4926`). Closing that takes the
theorem at every fuel of `reval` (*forecast* 100–300 changed lines: `IH` and `pass-refines` tie the two fuels
together, `Refine:4587-4588`, `:4852`), a real claim for a run that ran out (300–800 lines), and monotonicity
for `eval_ir`. Until then, a partial claim should say that it is about `reval`.

## The other logics

| Logic | What it is for | Why not here |
|---|---|---|
| **Iris** [1] | Threads that share state; invariants that mention invariants | Verne's semantics has neither. Its model needs statements that quantify over all statements, and AnTT has "no impredicative sort" (`rattle/antt/docs/kernel/core.md:47`). That makes it dear, not impossible. Step indexing alone is no obstacle, so the RFC's old reason was too strong |
| **VST** [2] | C, down to machine code | Tied to CompCert's C. Its triples are partial. Worth copying: a proof that walks the program forward, and an index that the user never sees |
| **Gillian** [3], and **JaVerT** [4] for JavaScript | Automatic proofs for dynamic languages, by symbolic execution | An outside tool, a solver and a second description of Julia would have to be trusted, and its answer isn't a proof that AnTT can use. Worth copying: one postcondition for each way to end, and predicates that hide the language's insides |
| **Characteristic formulae** (CFML, CakeML [5]) | A formula computed from the program, sound by one theorem | The nearest relative: CakeML's is over a semantics of `reval`'s style. It automates the rules above, so it can come after them |
| **Predicate transformers in Agda** [6] | The same idea as this one, in a type theory like AnTT's | This is the precedent |
| **Reachability logic** (K), **a logic over the IR** | See RFC 11's Alternatives | Its reasons stand |

No program logic in a *cubical* type theory was found, by a few searches. Nothing above uses anything cubical
beyond equality.

## Functions, and why no step indexing is needed

Other logics need step indexing because a function in the heap can have a specification about the heap. In Verne
a function value is a declaration's number. So "this field holds `f`" is a plain fact.

- **Contracts** are a table, one for each method. Recursion with partial claims goes by induction on the fuel,
  an old technique [8]. Total claims carry a measure.
- **Each contract has a resolution premise:** this call, in this world, runs this body (RFC 11, Proposal item
  4).
- **"The process is unchanged" can be false for a call of a user's method.** `apply` interns the call's tuple
  type (`eval/specs/EvalIr.antt:216-222`), so the first call with new argument types grows the store
  (`types/specs/Lib.antt:70-71`). Contracts need "unchanged except for a grown store", which is what
  `StoreFrame.antt` and its `SameBelow` are about. So calls need the frame lemmas.
- **What stays hard:** a closure kept in a mutable field whose specification mentions itself, or hides an
  invariant. Verne has no closures yet.

## The heap

Mutable structs have cells in `Process.heap` since #740, but **`reval` can't run a program that makes one**: it
refuses every definition form, and `Supp` is `⊥` for them (`Refine:4572-4576`). So the heap stage waits for RFC
04's Proposal 5.

- **First,** a relation: "every cell that was there, outside this set, is unchanged". A reference holds its
  cell's number, so "different objects" is `a ≠ b`. That covers programs with a known handful of objects.
- **Then,** a separating conjunction, for lists, trees and arrays of references. **One trap:** a new cell's
  number is the heap's length, so a triple that names it is true alone and false in a larger heap. The frame has
  to be part of the triple [7], and addresses never named.
- **One thing is easier:** the spec's heap only grows, so nothing is ever freed.

## What it needs from other RFCs

| From | What | What it unlocks |
|---|---|---|
| **RFC 04, Proposal 6** | `lower-refines` in a `lemmas/` directory | Use outside `lower/proofs/` |
| **RFC 04, item 2** (4a) | The bridge from `eval_ir` to `eval_ir_in` | Statements after a program's first definition |
| **RFC 04, item 4** (4b) | The program-level theorem | Claims about `run_program`, the ones to publish |
| **#346** | Fuel monotonicity for `eval_ir` | "This answer, or out of fuel" at the binary's fuel |
| **RFC 04, item 8** (Proposal 5) | `reval` runs bodies, through the shared `dispatch`, with fuel that still limits depth | Rules for calls and recursion; structs; the heap |
| **RFC 02** | The depth limit as *room left* (`move-above`), not as a depth reached | A contract says "at least `d` levels free" and holds above any stack |
| **RFC 02** | `Refines` keeps its shape: some `k`, then every `f` | Nothing changes here. One fuel budget (#664) is `eval_ir`'s affair |
| **RFC 02** | Handlers as data | A rule for `catch` that says what it catches |
| **RFC 01** | Running out and "unsupported" can't be caught | Partial claims stay true once `catch` exists (M10) |

The logic never reasons about the machine's stack itself. That is RFC 02's and `lower-refines`' work.

## Stages

All *forecasts*. Based on the toy, on the demonstrator (192 lines, 86 for the proof), and on `RevalLen.antt`
(363 lines, one induction over all forms).

| Stage | Content | Lines | Waits for |
|---|---|---:|---|
| 0 | `t-seq`, `t-while` and the step to `eval_ir`, over the real `reval`; the demonstrator redone with them | 250–400 | Nothing |
| 1 | The other forms that `reval` runs today, `for` among them, and facts about `Int64` and the commonest builtins | 350–600 | Stage 0 |
| 2 | Calls and recursion, with resolution premises | 500–900 | RFC 04's item 8; `SameBelow` |
| 3 | The heap relation | 100–250 | RFC 04's item 8 |
| 4 | A formula generator; a separating conjunction | Not forecast | A program that needs them |

**Stage 0 is the experiment.** *It supports the plan* if the demonstrator's own proof gets shorter. *It refutes
it* if it doesn't: then plain induction is the better tool. The rules' own lines are counted apart. One program
can't pay them back, so the case for them also needs a second one. It can live in `lower/proofs/`, as the
demonstrator does.

## What working it out found

Writing the rule for `while` asks in which context the condition runs. Verne's answer differs from Julia's: a
`break` in a loop's condition, or in what a `for` goes over, leaves the *enclosing* loop. That is a bug in
Verne's spec, in both semantics, so no proof could see it. See [loop-conditions.md](loop-conditions.md).

## Sources

1. Jung and others, [Iris from the Ground
   Up](https://people.mpi-sws.org/~dreyer/papers/iris-ground-up/paper.pdf), JFP 2018.
2. [Verified Software Toolchain](https://vst.cs.princeton.edu/); Cao and others,
   [VST-Floyd](https://www.cs.princeton.edu/~appel/papers/VST-Floyd.pdf), JAR 2018.
3. Fragoso Santos and others, [Gillian: Compositional Symbolic Execution for
   All](https://arxiv.org/abs/2001.05059), 2020; [Gillian: A Multi-Language Platform for Unified Symbolic
   Analysis](https://arxiv.org/abs/2105.14769), 2021.
4. Fragoso Santos and others, [JaVerT: JavaScript Verification
   Toolchain](https://www.doc.ic.ac.uk/~pg/publications/FragosoSantos2018JaVerT.pdf), POPL 2018.
5. Guéneau and others, [Verified Characteristic Formulae for CakeML](https://cakeml.org/esop17.pdf), ESOP 2017;
   Owens and others, [Functional Big-step Semantics](https://cakeml.org/esop16.pdf), ESOP 2016.
6. Swierstra, Baanen, [A Predicate Transformer Semantics for
   Effects](https://webspace.science.uu.nl/~swier004/publications/2019-icfp-anne.pdf), ICFP 2019.
7. Charguéraud, [Separation Logic for Sequential
   Programs](https://www.chargueraud.org/research/2020/seq_seplogic/seq_seplogic.pdf), ICFP 2020.
8. Nipkow, [Hoare Logics in Isabelle/HOL](https://isabelle.in.tum.de/~nipkow/pubs/MOD2001.pdf), 2002, for
   recursive procedures proved by induction on the depth of recursion.
