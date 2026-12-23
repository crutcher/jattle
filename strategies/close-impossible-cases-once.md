# Close impossible cases once

**Signal.** A lemma splits on two (or more) constructors and most of its clauses are `= absurd h`:
the hypothesis `h` is a relation that holds only on a few constructor pairs (Front's `OutRel`, types'
`Flags` predicates), and every other pair is written out to say it can't happen.

**Move.** Keep the clauses that do work, then write one catch-all clause with variables where the
impossible clauses differ: `bind-out K L kl o fl s1 rs1 eq m = absurd eq`.

**Why it works.** The checker covers the catch-all by splitting the remaining constructor
combinations itself, and on each one the hypothesis's type computes to `⊥` (or to something the shared
right-hand side refutes). That holds whether the relation is defined with a catch-all (`OutRel o fl =
⊥`) or lists every constructor (types' `Flags` predicates): what matters is that it computes on
constructors.

**Example.** #884, and #888–#890 (about 90 more clauses across eleven crates): Front's `bind-out`, `vstep-out`, `later-out`, `now-out` and `runs-of` (nine absurd
clauses each), and eight lemmas in types' `Flags` and `Layout`: 83 clauses became 13, statements
unchanged.

**When it doesn't work.** When the impossible clauses close on different evidence (`absurd pr` in one,
`absurd pr.1` in another), or on a lemma rather than the hypothesis itself (`absurd (none-ne-some _ h)`,
whose type doesn't compute to `⊥`), or when one case's hypothesis needs another value to reduce first
(lower's `each-zero`): keep those clauses, and collapse the rest.
