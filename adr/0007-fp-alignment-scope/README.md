# 0007: Specs align with standard functional-programming structures, locally

- **Status:** Accepted, 2026-12-23
- **Decided by:** the maintainer

## Context

Verne's specs model state, errors, output and context in AnTT. Existing FP research has standard,
lawful structures for these (mtl and transformers monads, lawful lenses, `Control.Monad`'s
combinators, pattern synonyms). Aligning with them lets Verne borrow that research and its laws. A
strong alignment would also make a translation of AnTT and Rattle to Haskell direct, but the
dependent types and proofs may be too far apart to bridge in full.

## Decision

- **Prefer FP-standard representations:** when choosing a representation, prefer the one that would
  translate to idiomatic Haskell with the proofs erased (agda2hs-style). Where the prover forces a
  non-idiomatic shape, keep the idiomatic equation as a lemma (as `steps-foldM`).
- **Haskell translation is the yardstick, not a task:** no translators, GHC builds or Haskell output
  unless the maintainer asks.
- **Parser ideas from Parsec and Megaparsec** (`many`, `sepBy`, `chainl1`, expression tables, recovery)
  are borrowed only where they simplify or strengthen Verne's parser (a JuliaSyntax port: lookahead,
  no backtracking, error recovery, event output), not for alignment's sake.
- **Local unification:** what is borrowed connects by the obvious one or two steps to the FP stack in
  `crates/rattle/facts` (the parser monad as a `MonadCore` instance, a loop as `Control`'s combinator,
  output by `tell_at`, context by `Reader`), so it stays well formed against the classes `facts`
  models. No machinery that nothing uses.

## Consequences

- `facts`' README describes its FP stack and points here.
- Unused classes are removed (as Map and Vector were, #909).
