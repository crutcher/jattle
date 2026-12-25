# 0008: The fidelity contract: Verne refines one reference Julia, and every observable has a class

- **Status:** Accepted, 2026-12-25
- **Decided by:** the maintainer, adopting RFC 08 on #923 ("byte-for-byte is unreasonable")

## Context

SPEC's first goal said that Verne prints what the reference Julia prints, and the conformance tests
compared byte for byte. But Julia doesn't print one thing. The same 1.14.0-rc1 binary, on one machine,
gives three different values for one float `sum` (by the vector width its command line allows),
orders stdout and stderr differently on a file and on a pipe, fuses some `muladd` sites and not others
as LLVM sees fit, and prints `gensym` numbers and type hashes that depend on the process and the build.
Without a rule, specs for float reductions (M8), math functions (#793), `Dict` order (M9) and error
texts (M10) would each pick one of these by accident, and a version bump would rewrite them all with no
record of why.

RFC 08 measured this (its draft PRs, #929 and #1499): every line that varied across eight rc1 command
lines, the nightly and 1.12.6 fell into a class; `-O1` gave in-order reductions and changed no
conformance expectation; `exp` and `x^n`, rebuilt from a few specified operations with the reference
build's choice at each `muladd` site, matched rc1's bits on 10^6 inputs each.

## Decision

1. **Verne's claim is refinement.** Where Julia may choose, Verne makes one of Julia's choices. The
   conformance tests check it against one **reference profile**: the official Julia build for 64-bit
   Linux on x86-64 with FMA, at the version in `tools/reference_julia`, one thread, run as
   `julia -O1 --startup-file=no` everywhere.
2. **Every observable has a class:** Exact, Profile (exact given the profile), Relation (equal up to a
   named normalisation), Any (Julia may print many things; nothing is compared), or Refused (SPEC's
   "not supported"). Each conformance program says how it is compared, in a `# compare:` header.
3. **Several profiles can be named.** An expectation belongs to the reference unless it is written for
   another profile, such as a patched 1.14 build or ARM later. Some tests compare a result's structure
   rather than its printed bytes.
4. **Math is Julia's own source,** copied with provenance over a small set of intrinsics with bit-level
   specs. Each `muladd` site is fused or not as the reference build compiles it, recorded in a
   per-site fusion map: rc1's unfused final `muladd` in `x^n` is copied.
5. **The Julia version is data:** a drift run, a ledger of differences with their upstream changes,
   and a playbook for each bump. Verne tracks one version at a time; no proof carries a version
   parameter.

The contract, with its tables and rules, is
[docs/design/fidelity.md](../../docs/design/fidelity.md).

## Consequences

- SPEC's goal reads as refinement against the reference profile, not "byte for byte".
- The harness (`tests/conformance/regenerate.sh`, `tools/shell/compare_julia.sh`, the difftests) runs
  the profile's command line, and per-program headers replace its ad hoc normalisations.
- Specs of reductions, math functions, hashes and names follow the rules of fidelity.md, and say which
  class their output is in where it isn't Exact.
- A difference Verne makes on purpose is still ADR 0001's: this decision fixes what "the same" means,
  not when Verne may differ.
- The follow-up work is filed as issues and listed on #923.
