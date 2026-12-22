# 0001: Jattle may fix a proven bug in Julia instead of copying it

- **Status:** Accepted, 2026-12-18
- **Decided by:** the maintainer

## Context

Jattle's specs are its definition of Julia, and the conformance tests hold them to Julia 1.13.5 by
comparing output ([the spec](../../docs/SPEC.md#what-verified-means-here)). So by default Jattle
copies what Julia does, mistakes included.

Some of what Julia does is plainly a bug: a crash on valid or invalid input, an answer that
contradicts Julia's own documented behaviour, or a case that is handled differently from all its
neighbours for no reason. Copying such a bug into a spec has a cost beyond conformance. A crash
can't be a value of a total function, so the spec would need an outcome for "Julia fails here" that
no correct implementation wants, and every proof would carry it.

## Decision

Where Jattle can show beyond reasonable doubt that Julia has a bug, and the bug is recorded as an
issue labelled `upstream-julia`, Jattle may implement the correct behaviour instead of the bug. This
is most worth doing where copying the bug would complicate the formal specs.

A case qualifies only when all of these hold:

1. **It is shown, not suspected.** There is a minimal reproduction against the reference Julia, and
   the cause is found in Julia's source, or the behaviour contradicts Julia's documentation or its
   own handling of every comparable input.
2. **It is recorded.** An issue labelled `upstream-julia` holds the version, the reproduction, the
   cause and what Jattle does instead, so that the bug can be reported upstream later.
3. **The fix is the obvious one.** Jattle does what Julia does in the comparable cases, or what its
   documentation says. Where the correct behaviour is open to argument, Jattle copies Julia.
4. **It is written down here.** A file in this folder records the case.

## Consequences

- Each spec states its deliberate differences from Julia where it makes them, citing the case.
- The conformance tooling sets the affected inputs aside, and says how many it set aside, so that a
  difference is never hidden among passes.
- When the reference Julia moves to a version that fixes the bug, the case is closed and the
  conformance tests stop setting its inputs aside.
- This decision allows a fix. It doesn't require one: copying a bug stays the default whenever the
  case is unclear.

## Cases

The list is `tools/python/adr_cases.py`'s, which also names where each case is encoded; presubmit checks that this
table, the write-ups and those places agree with it. Add a case there first.

| Case | Bug | Issue |
|---|---|---|
| [0001](0001-overlong-utf8-after-word.md) | The lexer throws on a word followed by an overlong UTF-8 encoding (closed: fixed in Julia 1.14) | #45 |
| [0002](0002-prime-after-closing-delimiter.md) | A `'` after a closing quote opens a character, swallowing the code after it | #47 |
| [0003](0003-prime-after-suffixed-prime.md) | A `'` after a suffixed adjoint opens a character, swallowing the code after it (new in 1.14) | #370 |
| [0004](0004-unsound-tuples-of-unions.md) | `<:` is unsound on tuples of unions | #540 |
| [0005](0005-no-vararg-length-split.md) | `<:` doesn't split a `Vararg` on the left by length | #579 |
| [0006](0006-kind-cover-over-tuples.md) | `<:` isn't transitive through `Type{T}`'s kind cover over tuples | #598 |
