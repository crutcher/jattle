# Quick fix 04: #664's text no longer matches how callees get fuel, and should choose the fuel's shape

*Issue draft (an edit to #664's body), not filed. Checked 2026-12-23 against `4b500b9` and #664's body; timings from RFC 10's review at `7f00e9a`. Source: RFC 10, corrected by its review. Labels: `area:eval`.*

## Problem

#664 says each call into a method body runs with its own fuel, `spec.call_fuel` = 2³². No
`call_fuel` exists at `4b500b9`. Today `run_from` passes each statement's step `f - 1`, the caller's
remaining fuel (`crates/verne/eval/src/eval_ir.rt:888`), and `run_callee` runs the body with that budget
(`eval_ir.rt:541-566`; in the spec, `runner` gives a body "the caller's left (#664)",
`crates/verne/eval/specs/EvalIr.antt:486-491`). The caller's own count doesn't go down by what the
callee used. So any one loop is capped at `FUEL` statements, while total work through calls is still
unbounded: that half of #664's problem stands.

As written, #664's fix would make `FUEL = 1000000` (`crates/verne/cli/src/lib.rt:36`) a budget for the
whole run. That stops any program after about 0.3 s of work on the shipped binary, and about 0.04 s on
one with quick fixes 06 and 07. #664 has to land with a larger CLI budget (quick fix 05).

#664 also reshapes `run_from_with` (it returns the fuel left), so it is the time to choose where fuel is
charged, before any engine runs several statements as one step. Two shapes allow that:

- **At back-edges and calls only.** `run_from_with` then no longer decreases fuel on a forward step, so
  it needs a second measure, and `run_from-walk` (`crates/verne/eval/lemmas/Walk.antt:38`) must count
  steps apart from fuel. `Refines` keeps its shape (`crates/verne/lower/proofs/Refine.antt:5199-5202`).
- **One unit per statement, exactly.** A block of `n` statements run as one step is charged `n` at its
  entry, and falls back to the statement stepper when less than `n` is left. Every theorem stays as it
  is.

## Fix

Rewrite #664's first paragraph to describe the code above, and add: "Choose the fuel's shape here (at
back-edges and calls, or one unit per statement with block charging). Land with a CLI budget of its own,
much larger than the test budget (quick fix 05), and state fuel monotonicity (#346) for the shared
budget."

## Done when

#664 describes the current code, names the fuel shape it adopts, and names its dependency on the CLI
budget.
