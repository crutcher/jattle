# RFC 10: A performance runway that keeps the contracts

> **Verdict: pending review.** Brief: [../reviews/10-performance-runway.md](../reviews/10-performance-runway.md).

*Scratch draft, 2026-12-23, against `main` at `7f00e9a`. Not a decision. Paths without a prefix are under
`crates/verne/`; line numbers at `7f00e9a`. Rattle paths are in the pinned Rattle checkout
(`rattle/` in the Rattle checkout, commit `3237c14`). Research behind it: the perf report (all of
it) and the base report's load measurements (§2.4), in `docs/frontier/research/`.*

## Context

Verne is Julia 1.14's core, written in Rattle (a verified language that looks like Rust), with specs and
proofs in AnTT (a type theory that looks like Agda). Today it runs a tree-walking evaluator over a
`CodeInfo`-like IR (`eval/src/eval_ir.rt`), proved equal to its spec (`eval/specs/EvalIr.antt`). SPEC lists
"speed that competes with Julia's compiled code" as a non-goal and "room for a JIT" as a horizon goal (#101).
The performance milestone is **T4** (#243), with benchmarks against Julia (#121), a leaf dispatch cache
(#352) and an `invoke` seam for a later backend (#353).

Milestones involved (`docs/SPEC.md:244-256`): **M7** functions and dispatch (landing now, #740), **M8**
heap and arrays (#27), **M9** parametric types (#28), **M10** exceptions (#29), **M11** the prelude in
Julia (#30), and the horizon goal of loading upstream Base.

Code touched: `eval/src/eval.rt` (`base_name`, `read_global`), `types/src/type_of.rt` and
`types/src/lib.rt` (builtin type lookup, `well_formed`), `dispatch/src/lib.rt`, `cli/src/lib.rt` (the
fuel budget), and `cli/verne/BUILD.bazel` (how the binary is compiled).

## Problem

Speed isn't the far-out problem. Three design choices are, because every later speedup depends on them:

1. **What the contracts observe.** If a spec fixes internals (how the store grows, how fuel is counted
   per statement), a cache hit or a fused statement can't meet it, and every faster engine needs a new spec.
2. **Where control state lives.** Calls recurse on Rattle's native stack, so no later engine can suspend,
   inspect or resume a run (see RFC 02 below).
3. **Whether Rattle can ever run generated code.** Rattle has no `asm!`, no `mmap` and one target, so a
   native JIT isn't available to design around.

Meanwhile a cheap factor of several sits in plain sight, per-call costs grow with the size of the program
(so a loaded Base would make each call about 100 µs), and ordinary programs already hit the fuel limit:
any single loop of about 100,000 iterations stops with "out of fuel".

## Evidence

**Speed today.** Measured by the perf report on `bazel-bin/crates/verne/cli/verne/verne`, under
`nice -n 19 taskset -c 16-31` on a loaded machine (load 6–12), mostly single runs, so ±20% or worse. Not
re-measured for this draft.

| Program | Verne | Julia `--compile=min` | Compiled Julia, per unit |
|---|---|---|---|
| nested loops, 400 × 1000 | 2.42 s | 0.18 s | 0.75 ns per iteration (Verne 6.0 µs) |
| collatz summed to 30,000 | 18.6 s | 1.96 s | 0.71 ns per step (Verne 6.6 µs) |
| fib(25) | 0.95 s | 0.08 s | 1.7 ns per call (Verne 3.9 µs) |

- Verne is about 10–20× behind Julia's own interpreter mode and 2,400–9,000× behind compiled Julia. It
  runs about 2–3 million IR statements per second (estimated from Julia's `code_lowered` statement
  counts, not Verne's IR). Loops scale linearly: collatz from 10,000 to 30,000 is 3.37× the steps and 3.33×
  the time. *Perf report.*
- The base report measured a 50,000-iteration `while` loop over two globals at 0.23 s (about 4.6 µs per
  iteration). *Base report.*

**Where the time goes.** `perf` is blocked on this machine (`perf_event_paranoid = 4`), so the perf report
sampled with `gdb` (`research/probes/perf/samp.sh`, `agg.py`; samples kept in `research/probes/perf/out/`).
The collatz run gave 94 samples, so shares are approximate.

- **About 77% of samples are in builtin-name lookup** (`eval::eval::base_name`, inclusive; `types::builtin`
  46% self, `types::type_of::named` 14% self). *Perf report.*
- The path for `n % 2`: `read_global` scans Main's globals linearly, finds nothing, and calls `base_name`
  (`eval/src/eval.rt:134`). `base_name` asks `type_value` (`eval.rt:143`) *before* `op_of` (`eval.rt:146`).
  *Rechecked.* `type_value` reaches `named` (`types/src/type_of.rt:140`), which loops over the 35 builtin
  declarations (`types/src/builtins.rt:11`, `COUNT = 35`), and `builtin(i)` (`types/src/lib.rt:150`) builds
  each one's `Decl`, allocating its name. *Rechecked.* Then `run_builtin` calls `op_of`, a chain of byte
  comparisons, up to three times (`eval/src/reflect.rt:105`, `eval/src/builtins.rt:1724-1738`). *Perf
  report; the call sites are where it says.*
- **The workaround measured 4×.** Binding `P = +; L = <; R = %; T = *` as Main globals in the Julia program,
  so `read_global` finds them first, took the nested benchmark from 2.41–2.52 s to 0.59–0.62 s (three runs
  each). *Perf report.*

**Per-call cost grows with program size.** *Perf report.*

| Probe | Result | Reading |
|---|---|---|
| 20,000 calls with 2 / 200 / 1,000 / 2,000 unrelated `struct` declarations | 0.11 / 0.32 / 1.12 / 2.17 s | about 50 ns per declared type per call |
| 10,000 calls to a function with 1 / 9 / 27 methods | 0.05 / 0.08 / 0.12 s | about 270 ns per method per call |
| 10,000 reads of the last of 100 / 1,600 / 6,400 globals | 0.05 / 0.18 / 0.90 s | linear scan |

- The per-type cost: `apply` (`eval/src/eval_ir.rt:519`) interns the call's tuple type by linear search
  and reruns `well_formed` over the whole store (`types/src/lib.rt:227`) on every call. The spec's `apply`
  tests `wf_from` too (`eval/specs/EvalIr.antt:215`). *Rechecked (definitions); the per-call link is from
  the perf report.*
- The per-method cost: `dispatch` (`dispatch/src/lib.rt:142`) scans one table shared by all functions,
  running `is_subtype_fast` on each entry. *Perf report.*
- A loaded Base has thousands of types and hundreds of methods per generic function (`Core.kwcall` has
  1,206, `iterate` 288, `show` 258; base report), so a call would cost on the order of 100 µs
  (extrapolated, perf report).

**The fuel limit.**

- `FUEL = 1000000` per top-level statement (`cli/src/lib.rt:35`; the spec's `fuel`, `cli/specs/Lib.antt:74-75`).
  *Rechecked.* A callee starts with the caller's remainder, so total work is unbounded (`fib` runs) but any
  single loop is capped.
- `while i < 100000` in one function, and `for i in 1:200000` at top level, end with "verne ran out of
  fuel". *Perf and base reports.*
- #664's text says each call runs with `spec.call_fuel = 2³²`. *Rechecked (issue text).* The code no
  longer does that: `runner` gives a method body "the caller's left (#664)" (`eval/specs/EvalIr.antt:496-497`).
  #664 also asks for one budget shared by the whole run; with today's 1,000,000, that would stop *any*
  program after about half a second of work.

**The binary and the platform.**

- `cli/verne/BUILD.bazel` declares `rattle_binary(name = "verne", ...)` with no `o3`. *Rechecked.* Rattle's
  rules say "a binary gets a dev build, or with `o3 = True` the fastest code" (`rattle/bazel/rules.bzl:12`).
  *Rechecked.* So the proved binary is probably compiled at dev level; no build log was read.
- Rattle supports one target, `x86_64-linux` (`rattle/docs/REFERENCE.md:44`), has no `asm!` or `core::arch`
  (`REFERENCE.md:520`), and no `mmap` or `mprotect` in `os::linux` (`REFERENCE.md:521`). *Rechecked.* No
  Wasm target is mentioned (perf report, grep).
- `Value` is a tree with no sharing: every slot or SSA read clones it, and reading an 800-tuple costs about
  11 ns per element. *Perf report.*

## Proposal

A staged roadmap, where each stage keeps the contracts and has a measurement that justifies it.

### The roadmap

| Stage | Work | Gate | Proof burden |
|---|---|---|---|
| 0 | `o3 = True`; recognise builtins before type names, without building `Decl`s; `op_of` once per call; raise the CLI budget; commit a benchmark set | Done: 77% of samples, 4× by workaround | Very small: disjoint-names lemma |
| 1 | No per-call cost that grows with program size: `well_formed` carried as an invariant, indexed globals and interning, per-function method tables | The per-type and per-method probes go flat | Index invariants under the list model |
| 2 | Observation relation (RFC 03), explicit frame stack (RFC 02), shared value payloads | M8 starts; allocation and cloning dominate the profile | Real work, no behaviour change |
| 3 | A resolved ("linked") IR and a tight evaluator; call-site and leaf caches (#352, #353) | Dispatch and name resolution still above about 25% after stages 0–1 | A new form and a simulation proof |
| 4 | Inference for the scalar subset; per-signature unboxed register code, run by a second proved evaluator | Tag checks and boxing dominate the scalar kernels | Inference soundness and refinement; research-sized |
| 5 | Machine code or Wasm | Stage 4 measured and not enough, **and** Rattle can execute or target it | SafeJIT / CoreJIT scale |

Which fixes keep the contract (perf report):

| Fix | Contract change? |
|---|---|
| `o3 = True` | None: Rattle's backends share one theorem |
| Builtins before type names, or a byte scan over the name table without building `Decl`s | Same contract; a lemma that the names are disjoint, or that the new scan equals `named_from` |
| `op_of` once per call | None |
| `WellFormed store` as an invariant instead of a recheck | Prove the spec's `wf_from` test always true and keep it, or drop it |
| Index globals and interning by hash | Same contracts over the list model, plus an index invariant (whether Rattle's `HashMap` has usable contracts is unverified) |
| Per-function method tables, leaf cache (#352) | A cache proved equal to search, but see the first rule below |
| Resolved IR | A new spec for the form and a simulation proof against `CodeInfo` |
| Unboxed or typed code | New specs: slot types, and a refinement theorem |

### Rules to keep the later stages possible

- **Contracts observe behaviour, not internals.** Today `spec.apply` interns the call tuple into the
  returned store, and fuel counts statements. A cache hit that skips interning, or code that fuses
  statements, isn't equal to the spec. Use RFC 03's observation relation for engines below the spec, or
  dispatch on a list of argument types. Charge fuel at back-edges and calls only.
- **Split the budgets.** The CLI passes a practically unbounded one (2^62); conformance and fuzzing pass
  small ones. Prove fuel monotonicity (#346) so theorems read "for all sufficient fuel".
- **The IR stays `CodeInfo`-shaped.** Derived forms are produced from it and never replace it. One
  `invoke` point for calls (#353).
- **Don't design around a native JIT.** Keep the seam as "another evaluator of a lower form", and ask the
  Rattle project whether a Wasm target or an "execute code meeting this x86 spec" primitive is planned.
  Stages 4–5 can also be *ahead of time*: emit specialised code, compile it with Rattle's verified
  backend, and link the interpreter in for `eval` and uncovered methods.
- **Julia's world age helps.** A frame runs in a fixed world, so compiled code valid for that world stays
  valid while the frame runs, even across redefinition. A Julia compiler in this style needs invalidation
  *between* entries, not deoptimization *inside* a frame, so CoreJIT's hardest machinery isn't needed
  unless Verne speculates. Check this against binding partitions (`docs/design/world-age.md`) before
  relying on it.

### Frontier notes

- **No mechanized proof of a first-Futamura-projection compiler** (specialising a verified interpreter
  into a verified compiler) turned up in a few searches. weval (PLDI 2025, arXiv 2411.10559) does it
  unverified: 2.17× on SpiderMonkey, 1.84× on Lua. The practical form is a specialiser proved once to
  refine the interpreter, or translation validation per output.
- **SafeJIT** (arXiv 2611.28436, November 2026, abstract only): a JavaScript engine with a baseline JIT,
  inline caches and mark-and-sweep GC, proved in Lean 4 to *never crash*. That is evidence that
  machine-level JIT proofs are now affordable, short of functional correctness.
- **What to compile first** (stage 4): method bodies whose slots and SSA values can all be typed `Int64`,
  `Float64` or `Bool` from the dispatch signature, calling builtins only, or callees that dispatch on
  inferred types resolves to one method. It needs a result-type table for builtins, a small forward
  dataflow with a soundness lemma, and a typed register form refined against `run_from`.

## Alternatives

- **Do nothing until T4.** Cheap now, but the contracts keep fixing internals as M8–M10 land, and each
  later speedup then needs a new spec. The rules above cost nothing to adopt now.
- **Speed up the code under today's contracts only** (stages 0–1). Gets the factor of several, then stops:
  caches and fused statements can't meet a spec that fixes store growth and per-statement fuel.
- **Design for a native JIT now.** Rattle can't execute generated code or target anything but x86-64
  Linux, so it would be designing against a facility that doesn't exist.
- **Truffle/Graal-style partial evaluation, or RPython meta-tracing.** The production routes, but neither
  is verified, and neither fits Rattle.

## Experiment

Under one session, with a build of `verne` (under the common build rules: `nice -n 19 taskset -c 16-31`,
then `bazel shutdown`).

1. Build the binary twice, with and without `o3 = True`, and once with `base_name` reordered (builtins
   before type names) in an `_unproved` target.
2. Run the four kernels (nested loops, collatz, fib, the dispatch loop) on each, three runs each.
3. Read the build actions to confirm what optimisation level the proved binary gets today.

*Supports* stage 0 if `o3` and the reorder together give a factor of several without touching a contract.
*Refutes* the claim that lookup dominates if the reorder gives much less than the 4× the Julia-side
workaround showed. Either way the result replaces the forecasts above with measurements.

## Decide by

- **Stage 0: now.** Cost: a short stack of small PRs. It also fixes a user-visible failure (loops over
  100,000 iterations).
- **The rules: before M8's first layer**, where RFC 02 and RFC 03 are decided, since the observation
  relation and the frame stack are stage 2.
- **#664's restatement: now,** before anyone implements the single budget at 1,000,000.
- **Stages 3–5: horizon.** The cost of deciding late is small, since the rules matter more than the speed.

## Open questions

- Is there a target? "Within 3× of `julia --compile=min`" is a reasonable first one.
- Is a longer proof time for an `o3` binary acceptable in presubmit?
- Should fuel stay visible in behaviour at all, or only in the theorems?

## Related proposals

- **RFC 02, the machine:** frames, roots, handlers and effects as data, before M8. Its explicit frame stack
  is stage 2 here, and the precondition for any engine that suspends or resumes a run.
- **RFC 03, a heap that never collects, behind state interfaces:** its observation relation (`agrees`) is
  what a faster engine below the spec is proved against, instead of equality with the spec's internals.

## Would become

Stage 0 as a short stack under T4 (#243): `o3`, lookup order, the CLI budget, a `tests/bench/` set
feeding #121. #664 restated. The observation rule folded into #352 and #353.
