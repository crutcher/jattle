# Reach for the class hierarchy

**Signal:** any of these, while planning new code, writing a spec, or answering its goals:
- **new code is about to be written that threads state through a recursion or a loop** (an evaluator, a
  pass over a tree, a builder, a parser step), before any of its Rattle functions exist;
- a spec threads a state, stops with an error, reads a context, or appends output, and its combinators
  (`then`, `seq`, `with_…`) are being written by hand;
- a goal says that a run of steps keeps something (a length, a part of the state, an invariant), and
  the answer is turning into an induction over the steps;
- a lemma about a fold, a traversal or a loop over a list is about to be proved by induction, for a
  shape that isn't particular to the crate;
- two crates have each proved their own copy of a law about binding, sequencing or a part of a state.

**Move:**

**Before the code: plan the classes first.** For new code that threads state, the plan comes before
the first Rattle function, not after its goals appear. Retro-fitting a class onto finished code means
rewriting its specs, its contracts and every answer that unfolded the hand-rolled combinators; planned
first, the code is written in the class's shape and its proofs are instantiations from the start.
- Write the plan as a short note (on the issue, or at the top of the spec file): the state type; which
  parts each function reads (`Reader`, `magnify`), changes alone (`Lens`, `zoom`) or only appends to
  (`Writer`, `tell_at`); how a step fails and what it keeps (`St`); and which loops are `mapM`,
  `foldM` or `zipWithM`.
- Then write the specs as those structures, and only then the Rattle functions, one per combinator
  application: a function's contract is its spec applied to its arguments, a loop's invariant is the
  combinator's `Keeps` rule, and a recursion's measure is the structure's.
- Check the plan against [Choose what unfolds](choose-what-unfolds.md): what callers see is the class's
  laws, not the bodies.

**For specs and goals, new or existing:**

1. **Name the shape** in Haskell's terms, and find its structure in `crates/rattle/facts` ([its
   README](../crates/rattle/facts/README.md#modules) maps Haskell's names to the library's):

   | The spec's shape | Structure in `facts` | Laws that come with it |
   |---|---|---|
   | A step that may stop, keeping the state (`ExceptT e (State s)`) | `State` (`St`, `ret`, `bind`, `each`, `throw`) | the monad laws; `keeps-view-step`, `keeps-split-step`, `bind_view`, `each_view` |
   | A state with no failure (`State s`) | `PlainState` (`PSt`, `pst-core`) | laws by computation |
   | A part of the state acted on alone | `Lens` (`zoom`, `over`, `compose`), `Affine`, `Indexed` | the lens laws; the frame rule `keeps-zoom` |
   | A context passed down, read only | `Reader` (`ask`, `asks`, `local`, `magnify`) | `zoom-read`: a read leaves the state as it was |
   | Output that only grows (a trace, a log) | `Writer` (`tell_at`, `listen_at`, `censor_at`) | `tell_at-list`, `tell_at-tell_at`, `listen_at-tell` |
   | A loop over a list in a monad | `Control` over any `MonadCore` (`mapM`, `foldM`, `zipWithM`, `when`, `kcomp`) | the combinators' laws; `StateControl`'s `Keeps` rules |
   | A traversal or fold over a container | `Zoo`'s `Functor` ⊂ `Applicative` ⊂ `Monad`, `Foldable`, `Traversable`, `Semigroup` ⊂ `Monoid`; `Sequence` | the class laws, proved for each instance |

2. **Define the spec as the structure, or as an alias of it**, not as a parallel copy: eval's
   `MS S A` is `St S Exception A`, and its `pure`, `bind` and `traverse` are `ret`, `bind` and
   `each`. The crate keeps its own names, and the laws are the library's.
3. **Answer by citing the law**, with the instance's arguments given: the frame rule for "a builtin
   leaves the locals alone", `keeps-view-step` for "a bind through a view keeps the length".
4. **Where the prover forces another shape**, keep the idiomatic equation beside it as a bridge lemma
   (ADR 0007): lower's `steps-foldM` states that its statement loop is `foldM`, and `each-is-mapM`
   that State's `each` is `mapM`.
5. **A law that the structure lacks** goes into `facts`, proved for the class, not into your crate.

**Why it works:** the laws are proved once, by induction, in `facts`. An answer that cites one
instantiates it, so `grind` never has to unfold the combinator or recurse through a run of steps. The
frame rule settles "the rest of the state is untouched" without looking inside the step. A shape
written as a parallel copy gets none of this, and each crate pays for the same inductions again. It is
also [ADR 0007](../adr/0007-fp-alignment-scope/README.md)'s rule: prefer the representation that would
translate to idiomatic Haskell, and connect it to `facts`' classes by one or two steps.

**Example:** #838, `crates/verne/lower/proofs/RevalLen.antt`. The reference evaluator's `invoke_r` is
a `zoom` through `process_lens`, so `invoke-len` (a builtin keeps the locals' count) is one line,
`keeps-zoom rv.process_lens N (λ p s. refl) …`, and `store-len` is the same. Likewise
`with_value-state` and `then-len2` are `keeps-view-step` with their views. Eval's effects are facts'
`State` (`crates/verne/eval/specs/Monad.antt`), and its trace is told through a lens as `tell_at`
(`crates/verne/eval/specs/Eval.antt`, #864).

**Example of planning first:** eval's effects were first written as a monad of their own (#347), and
#838 moved them onto facts' `State`: `Monad.antt` became aliases, and the reference evaluator's
statements were restated through `process_lens`, so that lengths and frames came from `keeps-zoom` and
`keeps-view-step`. That move rewrote proofs that a plan made before #347's code would have written once.

**When it doesn't work:**
- **The instance arguments slow elaboration or `grind`:** give the instance and its arguments
  explicitly, and name the law's result with a typed `let` before the final `grind only`.
- **No structure fits after two tries:** don't force one. ADR 0007 asks for no machinery that nothing
  uses, and a shape particular to the crate stays in the crate ([Induction goes in
  lemmas](induction-goes-in-lemmas.md)).
- **The structure fits but its law is missing:** add the law to `facts` with its proof for the class,
  then cite it: a law that one crate needs is often one the class should have had.
