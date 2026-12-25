# 0001: Verne may fix a proven bug in Julia instead of copying it

- **Status:** Accepted, 2026-12-18
- **Decided by:** the maintainer

## Context

Verne's specs are its definition of Julia, and the conformance tests hold them to Julia 1.13.5 by
comparing output ([the spec](../../docs/SPEC.md#what-verified-means-here)). So by default Verne
copies what Julia does, mistakes included.

Some of what Julia does is plainly a bug: a crash on valid or invalid input, an answer that
contradicts Julia's own documented behaviour, or a case that is handled differently from all its
neighbours for no reason. Copying such a bug into a spec has a cost beyond conformance. A crash
can't be a value of a total function, so the spec would need an outcome for "Julia fails here" that
no correct implementation wants, and every proof would carry it.

## Decision

Where Verne can show beyond reasonable doubt that Julia has a bug, and the bug is recorded as an
issue labelled `upstream-julia`, Verne may implement the correct behaviour instead of the bug. This
is most worth doing where copying the bug would complicate the formal specs.

A case qualifies only when all of these hold:

1. **It is shown, not suspected.** There is a minimal reproduction against the reference Julia, and
   the cause is found in Julia's source, or the behaviour contradicts Julia's documentation or its
   own handling of every comparable input.
2. **It is recorded.** An issue labelled `upstream-julia` holds the version, the reproduction, the
   cause and what Verne does instead, so that the bug can be reported upstream later.
3. **The fix is the obvious one.** Verne does what Julia does in the comparable cases, or what its
   documentation says. Where the correct behaviour is open to argument, Verne copies Julia.
4. **It is written down here.** A file records the case, in [variants/](../../variants/README.md)
   (this folder until 2026-12-24).

## Consequences

- Each spec states its deliberate differences from Julia where it makes them, citing the case.
- The conformance tooling sets the affected inputs aside, and says how many it set aside, so that a
  difference is never hidden among passes.
- When the reference Julia moves to a version that fixes the bug, the case is closed and the
  conformance tests stop setting its inputs aside.
- This decision allows a fix. It doesn't require one: copying a bug stays the default whenever the
  case is unclear.

## Cases

The cases, their write-ups and the fork's patches are indexed in [variants/](../../variants/README.md);
`tools/typescript/src/adr_cases.ts` is the list, and presubmit checks the index against it.
