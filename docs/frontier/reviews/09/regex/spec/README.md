# regex_spec: PCRE2's matching for Base's regex subset, as a spec computed by the kernel

RFC 09's follow-up, item 5 (`docs/frontier/rfcs/09-foreign-surface-and-text.md`, Regex). `specs/Lib.antt`
is a fuelled backtracker over a pattern tree: it keeps what is left to match as a stack of frames, tries
each choice in PCRE2's order, and gives the first match, leftmost. When its steps run out it says so
(`out_of_steps`), never a match or a miss. There is no parser: a pattern is the tree PCRE2 would compile
it to, written by hand in the checks. The three rules of the five that are about syntax (rules 3 to 5)
are stated as the two functions a parser would call at a quantifier: `mode_after` (what follows a
quantifier) and `quantify` (what a quantifier may follow). `proofs/Lib.antt` computes the spec's answer
on each rule's witnesses and on four of Base's patterns by `refl`, and each is rc1's answer
(`witnesses.jl`, `witnesses.out`).

**Use it when** you want PCRE2's semantics for the subset in a form the kernel computes: as the spec a
Rattle matcher would be proved against, or to settle what a pattern does.
**Not for** matching text in a program: it has no parser, no UCP classes (a class is ranges of units, so
`\d \w \s` are ASCII, as under Julia's flag `a`), no case folding beyond ASCII letters, and no
backreferences, conditionals or variable-width lookbehind, none of which Base uses.

## How it is checked

`bazel build //docs/frontier/reviews/09/regex/spec:regex_spec` checks the spec and computes every witness. The
answers are rc1's, from `witnesses.out` (`julia +1.14.0-rc1 witnesses.jl`); offsets count from 0 here and
from 1 there, and a capture is its start and end. A planted JavaScript-style capture reset (each copy of
a repeat clears the captures inside it, `plants.json`) was refused by rule 1's witness, which found
`none` where rc1 gives `some (0, 1)`.

## Pitfalls

- **A choice must not compute the way it doesn't take.** Each branch is an `elim`, whose arms the
  kernel evaluates only when chosen, rather than a function such as `cond` of two computed results.
