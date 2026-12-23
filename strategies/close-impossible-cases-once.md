# Close impossible cases once

**Signal.** A lemma splits on two (or more) constructors and most of its clauses are `= absurd h`:
the hypothesis `h` is a relation that holds only on a few constructor pairs (Front's `OutRel`, types'
`Flags` predicates), and every other pair is written out to say it can't happen.

**Move.** Keep the clauses that do work, then write one catch-all clause with variables where the
impossible clauses differ: `bind-out K L kl o fl s1 rs1 eq m = absurd eq`.

**Why it works.** When the relation is itself defined with a catch-all (`OutRel o fl = ⊥`), the
checker covers the lemma's catch-all by splitting the remaining constructor combinations itself, and
on each the hypothesis's type computes to `⊥`. Nothing is stated twice: the relation says which cases
exist, the lemma handles them, and one clause closes the rest.

**Example.** #884: Front's `bind-out`, `vstep-out`, `later-out`, `now-out` and `runs-of` (nine absurd
clauses each), and eight lemmas in types' `Flags` and `Layout`: 83 clauses became 13, statements
unchanged.

**When it doesn't work.** If the relation is defined clause by clause with no catch-all, or by an
inductive family, the remaining cases don't compute to `⊥`: keep the clauses, or give the relation a
catch-all if that reads as well.
