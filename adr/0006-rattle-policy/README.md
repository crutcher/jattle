# 0006: Rattle is read-only for now; its gaps are filed as ready-to-file reports

- **Status:** Accepted, 2026-12-23
- **Decided by:** the maintainer

## Context

Verne builds against a pinned Rattle checkout (`../rattle`, [docs/TOOLCHAIN.md](../../docs/TOOLCHAIN.md)),
which is the toolchain for the current work, and Rattle's bootstrap is expensive to rerun. Verne keeps
finding Rattle gaps: missing std surface, tactic limits, macro limits. Before this decision the policy
was stated in a cadence table, two ADRs and memory, with three names for the same thing.

## Decision

- **Verne doesn't edit, fork, build or bootstrap Rattle for now.** `~/git/rattle` is read-only.
- **Each gap that costs a cycle becomes a Rattle note:** a verne issue labelled `upstream-rattle`,
  written so it could be filed upstream as it stands. Its sections:
  - **Repro:** a minimal example, with the message seen;
  - **Also:** related limits;
  - **Result:** what it costs Verne;
  - **Wanted:** the change, or alternatives;
  - **Workaround:** what Verne does meanwhile;
  - **Where:** the Rattle source files involved;
  - the line "Notes only, per the current no-Rattle-edits rule; to file upstream later", and the
    Rattle pin.
- **"Rattle note" is the one term** for such an issue.
- **Verne works around the gap on its own side,** by [0002](../0002-prove-to-a-proxy-at-the-boundary/README.md)
  (a proxy at a boundary) or [0003](../0003-build-our-own-surface/README.md) (our own surface over
  Rattle's machinery), never by waiting for the fix.

## Consequences

- META_CYCLE's Rattle stream row keeps only its cadence and points here.
- Filing upstream is a later decision of the maintainer's, case by case.
