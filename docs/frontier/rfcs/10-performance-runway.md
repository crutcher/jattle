# RFC 10: A performance runway that keeps the contracts

> **Verdict: revise.** 2026-12-23, Opus review of `7728b14`.
> The draft on `scratch/frontier` was checked against the code at `7f00e9a`. The changes listed here are
> made in the text below. With them, stage 0 is ready to adopt now, and the rest is ready as a roadmap
> once #664's fuel shape is settled. A follow-up the same day measured stage 1 on an unproved spike,
> swept per-call cost against program size, and rechecked the dispatch cost on `main` at `b7dd902`
> (quick fix 14).
>
> - **Stage 0 measured larger than forecast, with no contract change.** `o3` alone is 1.8–2.0× on the
>   kernels and adds 0.3 s to the verdict (5.3 s → 5.6 s). Recognising builtins first is 3.4–3.5× on the loop
>   kernels (the Julia-side workaround gave 4×). Together they give 8.3× on nested loops, 8.5× on collatz,
>   4.8× on `fib` and 3.3× on the dispatch loop. Nested and collatz end at 2.0× and 1.2× of
>   `julia --compile=min`; `fib` is still 4.2× behind it.
> - **The draft's lemma for the reorder was false.** `Int64`, `Float64` and `Bool` are both type names and
>   builtin names (`eval/src/builtins.rt:376-384`), so a plain reorder turns them into functions. The
>   lemma that holds: no name whose operation is a readable function (`fn_op`) is a type's name.
> - **The draft missed the costliest problem, program size.** A call costs (methods in the shared table) ×
>   (nodes in the type store), because `is_subtype` rescans the whole store for `bound`
>   (`types/src/subtype.rt:456`) about once per table entry. With 2,000 functions, 20,000 calls take 131 s
>   on the shipped binary (132 s at `b7dd902`). A loaded Base means on the order of a second per call,
>   not the draft's 100 µs. Computing `bound` once per dispatch is a one-PR fix (quick fix 14): the sweep
>   puts a call with 2,000 functions defined at 3.7 ms at O3 without it and 61 µs with it, growing linearly
>   (30 ns per function) instead of quadratically.
>   Stage 1's indexes (interning and globals, measured on a spike) then make loading linear: a
>   slice-A-shaped program takes 0.26 s at O3 against 1.42 s shipped, as RFC 07 forecast.
> - **The observation rule was overstated for #352.** A leaf cache that still interns the call's tuple type
>   (with interning indexed) equals today's spec exactly, so #352 needn't wait for RFC 03. The rule binds
>   engines that skip or reorder interning (stages 3–4), and it is due before those, not before M8.
> - **"Fuel at back-edges and calls only" isn't free, and isn't the only way.** It changes how
>   `run_from_with` recurses and needs `run_from-walk` restated. Exact per-statement fuel with per-block
>   charging (and a slow path when fuel is short) also lets later engines fuse statements. Decide it with
>   #664, which reshapes the same definition anyway.
> - **Smaller corrections.** A minimal loop runs out of fuel at 59,000–67,000 iterations (15–17 IR
>   statements each), not 100,000. The lookup share is about 71% (184 samples), and removing the lookup
>   saved 70–71% of run time. The per-type cost comes mostly from interning and dispatch, with
>   `well_formed` at 12%. The world-age rule holds for method bodies but not for top-level code.

*Scratch draft, 2026-12-23, against `main` at `7f00e9a`; revised by the review the same day. Not a decision.
Paths without a prefix are under `crates/verne/`; line numbers at `7f00e9a`. Rattle paths are in the pinned
Rattle checkout (`rattle/` in the Rattle checkout, commit `3237c14`). Research behind it: the perf
report (all of it) and the base report's load measurements (§2.4), in `docs/frontier/research/`. The
review's measurements, scripts and probes are in `docs/frontier/reviews/10/`, and its code changes are
`spike:` commits on `review/rfc-10`.*

## Context

Verne is Julia 1.14's core, written in Rattle (a verified language that looks like Rust), with specs and
proofs in AnTT (a type theory that looks like Agda). Today it runs a tree-walking evaluator over a
`CodeInfo`-like IR (`eval/src/eval_ir.rt`), proved equal to its spec (`eval/specs/EvalIr.antt`). SPEC lists
"speed that competes with Julia's compiled code" as a non-goal (`docs/SPEC.md:38`) and "room for a JIT" as
a horizon goal (`docs/SPEC.md:26`, #101). The performance milestone is **T4** (#243), with benchmarks
against Julia (#121), a leaf dispatch cache (#352) and an `invoke` seam for a later backend (#353).

Milestones involved (`docs/SPEC.md:244-256`): **M7** functions and dispatch (landing now, #740), **M8**
heap and arrays (#27), **M9** parametric types (#28), **M10** exceptions and text (#29), **M11** modules and
the CLI, including the prelude in Julia (#30), and the horizon goal of loading upstream Base.

Code touched: `eval/src/eval.rt` (`base_name`), `eval/src/eval_ir.rt` (`read_global`, `apply`),
`types/src/type_of.rt` and `types/src/lib.rt` (builtin type lookup, `intern`, `well_formed`),
`types/src/subtype.rt` and `types/src/fast.rt` (`is_subtype`, `bound`), `dispatch/src/lib.rt`,
`cli/src/lib.rt` (the fuel budget), and `cli/verne/BUILD.bazel` (how the binary is compiled).

`main` has moved since `7f00e9a` (to `941d256` at review time): mutable structs now live as cells in a heap
in `Process` (#818–#822). None of the code this RFC measures changed: `base_name`'s order, `FUEL`,
`is_subtype`'s `bound` and the BUILD file are as at `7f00e9a`.

## Problem

Speed isn't the far-out problem. Three design choices are, because every later speedup depends on them:

1. **What the contracts observe.** If a spec fixes internals (the order in which the store grows, how fuel
   is counted), an engine that does the same work in another order, or skips some of it, can't meet it,
   and needs a new spec.
2. **Where control state lives.** Calls recurse on Rattle's native stack, so no later engine can suspend,
   inspect or resume a run (see RFC 02 below).
3. **Whether Rattle can ever run generated code.** Rattle has no `asm!`, no `mmap` and one target, so a
   native JIT isn't available to design around.

There are three near-term problems too:

- **A cheap factor of several sits in plain sight.** Measured in review: 3.3–8.5× from `o3` and builtin
  recognition alone, with no contract change.
- **Per-call cost grows with the program, and faster than linearly.** Each call interns its tuple type by
  linear search, rechecks the whole store, and scans one method table shared by every function. For each
  table entry, the subtype test rescans the whole store. So a call costs table size × store size.
  This bites at M11, when the prelude in Julia defines hundreds of methods before the user's first line.
  With 500 one-method functions defined, a call costs about 0.25 ms even after stage 0's other fixes, so
  `fib(25)` (250,000 calls) would take about a minute. A loaded Base would cost about a second per call.
- **Ordinary programs hit the fuel limit.** A single loop of about 60,000 iterations stops with "verne ran
  out of fuel".

## Evidence

*Measured in review* means rerun on 2026-12-23 for this revision. The scripts, raw timings and probes are
in `docs/frontier/reviews/10/`. All runs used `nice -n 19 taskset -c 16-31` on a shared machine (load
average 4–16). Timings are user CPU seconds: for the kernels, the minimum over 8–10 runs, with medians
within 20% of it; for the size probes, the median of 3.

**Speed today, and after stage 0.** *Measured in review.* "Shipped" is the binary in the main checkout,
which is bit-identical to the review's own proved build at `7f00e9a`.

| Program | Shipped (proved, dev level) | `o3` (proved) | builtins first (dev) | both | Julia `--compile=min` |
|---|---|---|---|---|---|
| nested loops, 400 × 1000 | 2.49 s | 1.23 s (2.0×) | 0.72 s (3.5×) | 0.30 s (8.3×) | 0.15 s |
| collatz summed to 10,000 | 5.88 s | 2.90 s (2.0×) | 1.74 s (3.4×) | 0.69 s (8.5×) | 0.58 s |
| fib(25) | 1.00 s | 0.50 s (2.0×) | 0.46 s (2.2×) | 0.21 s (4.8×) | 0.05 s |
| dispatch loop, 30,000 | 0.30 s | 0.17 s (1.8×) | 0.18 s (1.7×) | 0.09 s (3.3×) | 0.03 s |

- Today Verne is 10–20× behind Julia's interpreter mode (16.6×, 10.1×, 20× and 10× above). The perf
  report's ratios to compiled Julia (2,400–9,000×) weren't rechecked.
- **Statement rate**, now counted with Verne's own IR: fuel is one per IR statement, and bisection
  finds the largest `n` that runs. `loop.jl`'s `while` loop costs 17 statements an iteration, quick fix
  05's loop 15, and a top-level `for` with a `global` 16. So the shipped binary runs about 3.5 million
  statements per second (50,000 iterations of `loop.jl` in 0.24 s), and the stage-0 binary about 28
  million (0.03 s). The perf report's 2–3 million, estimated from Julia's statement counts, was close.
- The "both" column is the unproved O3 build. The proved O3 build was 0–4% slower than the unproved one,
  within the noise. Adding `whole_program = True` made no difference.
- Loops scale linearly: collatz from 10,000 to 30,000 is 3.37× the steps and 3.33× the time (perf report;
  not rerun).

**Where the time goes.** `perf` is blocked on this machine (`perf_event_paranoid = 4`), so both the perf
report and the review sampled with `gdb` (`research/probes/perf/samp.sh`, `reviews/10/samp.sh`).

- **About 71% of the shipped binary's time is builtin-name lookup.** The perf report's 94 samples of
  collatz put `eval::eval::base_name` at 77% inclusive (`types::builtin` 46% self, `type_of::named` 14%
  self). *Re-aggregated from its kept samples.* The review's 90 further samples gave 66%; pooled, that is
  131 of 184, or 71% (95% interval about 64–78%). Nested loops: 73% of 44 samples. Removing the lookup
  measured the same: the reorder cut 70% of collatz's time and 71% of nested's. *Measured in review.*
- **The path for `n % 2`.** Lowering emits `Main.%`, so `user_call` reads it through `read_global`
  (`eval/src/eval_ir.rt:178`). That scans Main's globals, finds nothing, and calls `base_name`
  (`eval/src/eval.rt:134`). `base_name` asks `type_value` (`eval.rt:143`) *before* `op_of` (`eval.rt:146`).
  `type_value` reaches `named` (`types/src/type_of.rt:140`), which loops over the 35 builtin declarations
  (`types/src/builtins.rt:11`, `COUNT = 35`), and `builtin(i)` (`types/src/lib.rt:150`) builds each one's
  `Decl`, allocating its name. Then `op_of` (a chain of byte comparisons) runs about five times per builtin
  call: twice in `base_name`, then in `run_builtin` (`eval/src/reflect.rt:105`), `call` and `call_inner`
  (`eval/src/builtins.rt:1724-1738`). *Rechecked.*
- **The names overlap.** `op_of` gives `Float64`, `Int64` and `Bool` the operations 28–30
  (`eval/src/builtins.rt:376-384`), and all three are visible builtin types. `fn_op` excludes 28–30 and
  35 (`builtins.rt:174-178`). So "builtins before type names" must test `fn_op(op_of(n))`, not
  `op_of(n) != 0`; the reordered spike does, and prints `Int64`, `Float64` and `Bool` as types
  (`reviews/10/probes/vals.jl`). The lemma it needs: every name with `fn_op` has `type_value` none. This
  holds for the 48 names concerned, none of which is a type's name. *Rechecked.*
- **The workaround measured 4×.** Binding `P = +; L = <; R = %; T = *` as Main globals, so that
  `read_global` finds them first, took nested loops from 2.49 s to 0.67 s. *Measured in review; the perf
  report had 2.41–2.52 s and 0.59–0.62 s.*
- **After the reorder the profile is flat.** On collatz (92 samples, reordered dev binary), the top
  self-time entries are `eval_ir::step` 12%, `read` 10% and `op_of` 9%. Name resolution is still about a
  quarter of the time (`read_global` 20% inclusive, `op_of` 13% inclusive), followed by builtin calls
  (`run_builtin` 33% inclusive), allocation and `Value` clones. *Measured in review.*

**Per-call cost grows with program size.** *Measured in review* unless marked; the shipped binary, then
the stage-0 binary (O3, builtins first, `bound` once per call).

| Probe | Shipped | Stage 0 | Reading |
|---|---|---|---|
| 20,000 calls with 2 / 200 / 1,000 / 2,000 unrelated `struct`s | 0.10 / 0.32 / 1.34 / 2.44 s | 0.02 / 0.11 / 0.46 / 1.02 s | about 58 ns, then 25 ns, per type per call |
| 20,000 calls with 2,000 abstract types, or 2,000 globals | 0.60 s, 0.38 s | 0.27 s, 0.13 s | cheaper than structs |
| 10,000 calls to a function with 1 / 9 / 27 methods | 0.05 / 0.11 / 0.13 s | 0.01 / 0.02 / 0.04 s | small tables; too short to fit well |
| 2,000 calls with 125 / 250 / 500 / 1,000 one-method functions defined | | 0.04 / 0.14 / 0.51 / 1.94 s (O3 and builtins first only) | **×4 per doubling: quadratic** |
| the same, with `bound` computed once per call | | 0.01 / 0.02 / 0.03 / 0.07 s | linear, about 33 ns per function |
| 20,000 calls with 2,000 one-method functions defined | **131–149 s** | 1.3 s (86 s without the `bound` fix) | 6.6 ms a call, down to 66 µs |
| 10,000 reads of a global, behind 0 / 100 / 400 / 1,600 / 6,400 others | 0.04 / 0.05 / 0.09 / 0.20 / 1.07 s | | linear scan, about 4 ns an entry |

**The many-functions sweep.** *Measured in the follow-up* (`reviews/10/sweep.sh`, `probes/gen.py`'s
`sw_K_N.jl`): K one-method functions, then N calls of one defined after them. Per-call cost is (time with
N calls − time with none) / N, from medians of 3 interleaved runs (CPU seconds, load average 4.0–5.7,
`results/timing_sweep.txt`). Without the `bound` fix N is 4,000 (resolution about 3 µs a call), with it
40,000.

| Functions defined (K) | 0 | 125 | 250 | 500 | 1,000 | 2,000 | Growth |
|---|---|---|---|---|---|---|---|
| Shipped (dev level, reads type names first, `bound` per entry) | 5 µs | 40 µs | 135 µs | 445 µs | 1.74 ms | 6.56 ms | ×3.3–4 per doubling |
| O3, builtins first, `bound` per entry | under 3 µs | 20 µs | 70 µs | 258 µs | 973 µs | 3.74 ms | ×3.5–4 per doubling |
| Stage 0 (O3, builtins first, `bound` once per dispatch) | 1.0 µs | 4.5 µs | 8.0 µs | 15 µs | 29 µs | 61 µs | linear, 30 ns per function |
| Stages 0 + 1 (and the two indexes) | 0.8 µs | 4.0 µs | 7.2 µs | 14 µs | 26 µs | 56 µs | linear, 27 ns per function |

- **Without the fix, per-call cost is quadratic in program size.** It is about 1.6 ns × K² on the shipped
  binary. At Base's 27,500 methods that is about 1.2 s per call. *Extrapolated.*
- **With the fix it is linear.** The indexes take off the per-call interning (about 10%). What is left is
  dispatch's walk of the shared table, one `is_subtype_fast` per entry: about 0.75 ms per call at Base's
  size. *Extrapolated.* Per-function method tables (or an index on the shared table by the function's
  type) remove that term. This is the part of stage 1 the spike did not do.

- **The quadratic term.** Defining 2,000 functions takes 0.03 s; it is the calls. `dispatch`
  (`dispatch/src/lib.rt:142`) runs `is_subtype_fast` on every entry of one table shared by all functions
  (`lib.rt:85`). `fast_sub` falls back to `is_subtype` at any leaf that isn't a union, tuple or vararg, such
  as a function's type (`types/src/fast.rt:184`). `is_subtype` starts by computing `bound(store)`, a scan of
  the whole store (`types/src/subtype.rt:434-456`). On the 1,000-function probe, 97% of samples are in
  `bound`. Every method adds an entry and a few store nodes, so a call costs (entries × nodes). *Rechecked;
  measured in review.*
- **The per-type term.** On the 2,000-struct probe, after the reorder and with `bound` once per call:
  interning the call's tuple type by linear search (`types::find`, `types/src/lib.rt:106`, via
  `call_type`, `eval_ir.rt:503`) took 26% of samples, and `dispatch` 49% (its fast path tests the
  emptiness of types, which also walks the store). `well_formed` over the whole store (`eval_ir.rt:529`,
  `types/src/lib.rt:227`) took 12%, and the scan of Main's globals 9% (each `struct` binds a name).
  `apply` needs `well_formed` because `dispatch` requires `WellFormed store`, and the spec's `apply` tests
  `wf_from` too (`eval/specs/EvalIr.antt:215`). *Measured in review; definitions rechecked.*
- **A loaded Base, extrapolated.** Julia 1.14.0-rc1 starts with 27,541 methods in its one method table
  (`Core.methodtable`), 15,106 reachable from names in `Core` and `Base`, and 4,183 named types
  (`Core.kwcall` has 1,206 methods, `iterate` 288, `show` 258). *Rechecked in Julia.* The shipped binary
  costs about 0.8 ns per (entry × store node). With about 27,500 entries and a store of tens of thousands
  of nodes, one call would cost on the order of a second. With `bound` once per call it is still a few
  milliseconds (the linear terms). Per-function tables and indexed interning bring it back to microseconds.
  The draft's "about 100 µs" extrapolated a linear model, and was wrong for every stage. *Inferred from
  the measurements above.*

**The fuel limit.**

- `FUEL = 1000000` per top-level statement (`cli/src/lib.rt:35`; the spec's `fuel`,
  `cli/specs/Lib.antt:74-75`). `run_from` passes each statement `f - 1` (`eval/src/eval_ir.rt:929`), and a
  callee starts with that remainder (`run_callee`, `eval_ir.rt:602-620`). So total work is unbounded
  (`fib` runs), but any one loop is capped. *Rechecked.*
- **The cap.** `loop.jl` runs at 58,822 iterations and runs out at 58,823. Quick fix 05's loop runs out
  at 66,666, and a top-level `for` with a `global` at 62,500. `r_loop_100000.jl` and `r_loop_200000.jl`
  both end with "verne ran out of fuel" after 0.3 s; Julia prints `300000` for the first. *Measured in review.*
- #664's text says each call runs with `spec.call_fuel = 2³²`. *Rechecked (issue text).* The code no
  longer does that: `runner` gives a method body "the caller's left (#664)" (`eval/specs/EvalIr.antt:494-501`).
  #664 also asks for one budget shared by the whole run. At today's 1,000,000, that would stop *any*
  program after 0.3 s of work on the shipped binary, and after about 0.04 s on the stage-0 binary.
- **How fuel enters the theorems.** The spec's `run_from_with` recurses on fuel, one unit per statement,
  whether the statement falls through or jumps (`EvalIr.antt:475-487`). `run_from-walk`
  (`eval/lemmas/Walk.antt:38`) says a run with `k + f` fuel walks `k` statements, then resumes with `f`.
  `lower-refines` (`lower/proofs/Refine.antt:5038`) concludes `Refines`, which is "some `k` such that for
  every `f`, `eval_ir (k + f)` ends so" (`Refine.antt:5022-5026`). Only the CLI's rendering test mentions
  running out (`cli/src/tests.rt:136`); no conformance program depends on the budget's size. *Rechecked.*

**The binary and the platform.**

- `cli/verne/BUILD.bazel` declares `rattle_binary(name = "verne", ...)` with no `o3`. A proved binary is
  compiled whole, by its verdict (`rattle/compiler/backend/README.md:35`), with `-O3` only when `o3` is set
  and otherwise at the dev preset (`rattle/bazel/rules.bzl:179`, `:246`). "A verdict reads no object, and
  compiles the library at the program's level" (`backend/README.md:56`), so the O3 library objects that
  `rules.bzl:123-144` builds never reach a proved binary. `bazel aquery` shows the shipped verdict's
  command line with no `-O3` and no `--fuel`, so it is the dev preset. *Rechecked.*
- **What `o3` costs.** It changes only the verdict's compilation: each crate's proof is its own action,
  shared by both levels. In the review's cold proved build of `:verne` and `:verne.o3` (4.4 minutes wall,
  `--jobs=4`), the dev verdict took 5.3 s and the O3 verdict 5.6 s. In the main checkout's last full build,
  `verne`'s dev verdict took 13.9 s under other load. A second proved target for the same source needs a
  name like `verne.o3` (`rattle/docs/REFERENCE.md:32`). *Measured in review.*
- Rattle supports one target, `x86_64-linux` (`rattle/docs/REFERENCE.md:44`), has no `asm!` or `core::arch`
  (`REFERENCE.md:520`), and no `mmap` or `mprotect` in `os::linux` (`REFERENCE.md:521`). Its docs and README
  don't mention Wasm. *Rechecked.*
- `Value` is a tree with no sharing: every slot or SSA read clones it (`eval_ir.rt:160-164`). *Rechecked.*
  The perf report measured about 11 ns per element to read an 800-tuple. The review's rerun was too noisy
  to fit a slope (about 4 ns per element).

**Julia's world age.** A method body runs in a fixed world: in Julia 1.14.0-rc1, a function that
redefines `f` with `@eval` and then calls `f()` gets the old method, and `invokelatest` the new one. Top-level
code does not: a top-level `for` loop that redefines `h` with `@eval` sees the new method on the next
iteration (`reviews/10/probes/world.jl` prints `(1, 1, 2)`, then `1` and `2`). *Measured in review.*

## Proposal

A staged roadmap, where each stage keeps the contracts and has a measurement that justifies it.

### The roadmap

| Stage | Work | Gate | Proof burden |
|---|---|---|---|
| 0 | `o3 = True`; recognise a builtin's function before type names (or skip `named` for names that can't be types), without building `Decl`s; `bound` computed once per dispatch; `op_of` once per builtin call; a CLI budget apart from the tests'; a benchmark set with a program-size sweep | Measured: 3.3–8.5× on the kernels; 86 s → 1.3 s on 2,000 functions | Small: one finite lemma about names; `bound` threaded as a precondition |
| 1 | No cost that grows with program size, per definition or per call: interning by hash and indexed globals (measured: loading becomes linear), then per-function method tables (or an index on the shared one) and `well_formed` carried as an invariant | Loading linear (met by the spike); the many-functions sweep flat; before M11's prelude | Index invariants under the list model, as ghost fields outside the models |
| 2 | Observation relation (RFC 03), explicit frame stack (RFC 02), shared value payloads | M8 starts; allocation and cloning dominate the profile | Real work, no behaviour change |
| 3 | A resolved ("linked") IR and a tight evaluator; call-site and leaf caches (#352, #353) | Builtin calls, name resolution and dispatch still dominate after stages 0–1 | A new form and a simulation proof |
| 4 | Inference for the scalar subset; per-signature unboxed register code, run by a second proved evaluator | Tag checks and boxing dominate the scalar kernels | Inference soundness and refinement; research-sized |
| 5 | Machine code or Wasm | Stage 4 measured and not enough, **and** Rattle can execute or target it | SafeJIT / CoreJIT scale |

Stage 0 in detail, in the order the measurements favour:

1. **`o3 = True`** on `verne`: 1.8–2.0× on the kernels, 0.3 s more verdict time. `whole_program` adds
   nothing.
2. **Builtins first.** Either test `fn_op(op_of(n))` before `type_value` in `base_name`, with the lemma
   that no such name is a type's name, or keep the order and return `None` early from `type_value` when a
   name's first byte isn't an ASCII capital. Every seeded type name, and `Type`, `Int`, `UInt`, `Any` and
   `Tuple`, starts with one. The second keeps `base_name` as it is and needs a lemma over the 35 table
   entries only. The spike measured the first; both skip the same work on the hot names. 3.4–3.5× on the
   loop kernels.
3. **`bound` once per call** (quick fix 14). `dispatch` computes `bound(store)` and passes it down through
   `is_subtype_fast`'s helpers to `is_subtype`, each with `requires { bd ≡ sa.bound store }`. The answers
   are the same by construction. At O3 it took the 2,000-function probe from 86 s to 1.3 s, and changed
   nothing on the kernels.
4. **`op_of` once per builtin call**, passing the operation instead of the name. Worth about a tenth of the
   post-reorder profile.
5. **The CLI's budget** apart from the tests' (quick fix 05), with #664 restated (quick fix 04).
6. **A benchmark set** (`tests/bench/`, feeding #121): the four kernels, the program-size probes including
   the many-functions sweep, and a script that runs Verne and `julia --compile=min`.

Stage 1 in detail. *Measured on an unproved spike* (the review's follow-up, 2026-12-23: spikes `c961b68`
and `12af84d` on `review/rfc-10`, on top of stage 0's; files in `docs/frontier/reviews/10/`); the
forecasts are marked.

**What is quadratic in a load.** RFC 07's review measured slice-A-shaped programs (its generator, now
`reviews/10/probes/slice_a.py`) and found that defining grows about fourfold per doubling. Sampling the
shipped binary splits that growth three ways:

1. **Half of it isn't defining.** The program's 20 calls at the end each dispatch over the whole
   6,591-entry table, rescanning the store for `bound` per entry. They take 0.58 s of `a3k`'s 1.42 s, and
   2.6 s of `a_dbl`'s 4.6 s, where 54% of the samples are in `subtype::bound`. Stage 0's `bound` fix
   removes this (quick fix 14).
2. **Interning each signature by linear search.** `define` calls `sig_of`, then `tuple_of`, then
   `intern`, and `intern` calls `types::find` (`eval/src/define.rt:37-58`, `types/src/normal.rt:312`,
   `types/src/lib.rt:106-131`). Every signature is new, so each one scans the whole store. This was 26% of
   the samples on `a_dbl` without its calls.
3. **Looking names up by linear scan of Main's globals.** Each definition looks up its function's name
   (`eval_ir.rt:768`); a new function scans again to bind it (`eval_ir.rt:737-741`,
   `process.rt:216`); and `read_global` reads every type in the signature (`eval_ir.rt:181`). Once the
   store was indexed, this was what remained: defining `a_quad` still took about 0.5 s, and still grew
   about fourfold per doubling.

**The spike.** It adds two hash indexes, neither visible to the specs:

- **The type store's index**, in `Defs`: buckets of handles keyed by a hash of the node (`Vec<Vec<u32>>`;
  Rattle's `HashMap` isn't needed). Before each lookup it catches up with the store, which only grows and
  whose nodes never change, so it also finds the nodes that other paths intern. Within a bucket, handles
  are in store order, so a hit is `find`'s first match. `define` (through `sig_of`) and `call_type` (the
  per-call interning) use it.
- **The globals' index**, in `Process`: buckets of places keyed by the name, updated when a global is
  added. A lookup also scans the globals the index hasn't seen, so a global that another path adds
  (`reval`'s `assign`) is still found.

Neither changes an answer. All 70 programs of `tests/conformance/run`, the five slice-A programs and the
review's probes print the same as on the shipped binary.

CPU seconds (user + sys), median of 5 interleaved runs, load average 1.7–6.6
(`reviews/10/results/timing_slice.txt`):

| Program (statements, methods) | Shipped | `o3` only | Stage 0 | + store index | + globals index (stages 0 + 1) | Stages 0 + 1, dev level |
|---|---|---|---|---|---|---|
| `a_half` (3,593 / 3,398) | 0.51 | 0.28 | 0.16 | 0.14 | 0.13 | 0.31 |
| `a3k`, slice A's size (6,786 / 6,591) | 1.42 | 0.87 | 0.39 | 0.28 | **0.26** | **0.61** |
| `a_dbl` (13,310 / 13,115) | 4.61 | 2.99 | 1.12 | 0.65 | 0.52 | 1.24 |
| `a_quad` (26,482 / 26,287) | 20.77 | 11.42 | 3.41 | 1.64 | 1.12 | 2.57 |
| `a3k` without its 20 calls | 0.84 | 0.38 | 0.38 | 0.27 | 0.26 | 0.61 |
| `a3k` parsed only / lowered but not defined | 0.55 / 0.68 | 0.19 / 0.26 | 0.19 / 0.26 | 0.20 / 0.27 | 0.19 / 0.27 | 0.53 / 0.69 |

- **Defining is now linear and small.** On the shipped binary, defining takes about 0.16 / 0.66 / 3.1 s
  for `a3k` / `a_dbl` / `a_quad`. That is the program without its calls, minus its lowered-only variant,
  which is approximate, because the `if false` wrappers lower differently. From "Stage 0" on, the
  columns share their parsing and lowering code, so the differences between them are defining. At O3 the
  two indexes take `a3k` from 0.39 s to 0.26 s and `a_quad` from 3.41 s to 1.12 s. `a_quad` with both
  indexes is within 0.07 s of its lowered-only variant. Of the two, the store's index saves the most
  (`a_quad` 3.41 → 1.64 s); the globals' index saves the rest (→ 1.12 s).
- **RFC 07's forecast holds.** It was "well under a second (parse 0.6 s plus lowering)" for a slice-A load
  once defining is linear. Measured: 0.61 s at the dev level and 0.26 s at O3. Most of the gain on `a3k`
  is stage 0's: `o3`, and the `bound` fix for the 20 calls. The indexes matter more as programs grow:
  `a_dbl` takes 1.12 s → 0.52 s, and `a_quad` 3.41 s → 1.12 s.
- **What remains is parsing and lowering.** Parsing is about 5 µs a line at O3 (0.19 s for `a3k`'s
  37,951 lines) and 14 µs at the dev level. `names` (`lower/src/run.rt:40`, called per statement at
  `:165`) still copies every assigned global's name for each statement. That is linear per statement, and
  invisible here, because these programs' globals are mostly constants. The spike leaves it alone.
- **Per-function method tables aren't needed for loading,** since `define` pushes onto the table without
  a scan. They are needed per call (the many-functions sweep in Evidence).

**Proving it** (*forecast*). Keep each index as a field with a ghost invariant, and leave it out of the
model. Rattle allows both: a `ghost` field is an invariant, and an `impl Model` says what clauses see of a
type (`rattle/docs/REFERENCE.md:212`). The model then stays `pr.Defs`'s record and `pr.Process`'s.

- **The store's invariant:** every handle below the index's length sits in the bucket of its node's hash;
  each bucket lists handles below that length, in ascending order, each in its own bucket.
- **The lemma `find_ix ≡ find`** needs only `same_node a b → hash a ≡ hash b`. That is immediate, because
  the hash reads exactly the fields `same_node` compares. No claim rests on the absence of collisions:
  the buckets compare nodes.
- **The globals** need the same invariant over the names' bytes.

The cost is a few hundred lines of list lemmas, and `wrapping_mul`'s specification modulo 2^64. That is
two PRs, one for each index, before M11's prelude.

Which fixes keep the contract:

| Fix | Contract change? |
|---|---|
| `o3 = True` | None: Rattle's backends share one theorem (`rattle/compiler/backend/README.md:10`) |
| Builtins before type names, or `type_value` failing fast on names that can't be types | Same contract; a lemma that no `fn_op` name is a type's, or that every type name starts with a capital |
| `bound` once per dispatch | Same contracts; `bd ≡ sa.bound store` as a precondition |
| `op_of` once per call | None |
| `WellFormed store` as an invariant instead of a recheck | Prove the spec's `wf_from` test always true and keep it, or drop it |
| Index globals and interning by hash | Same contracts over the list model, plus an index invariant (whether Rattle's `HashMap` has usable contracts is unverified) |
| Per-function method tables, leaf cache (#352) | A cache proved equal to search. Equal to today's spec as long as it still interns the call's tuple type (see the first rule below) |
| Resolved IR | A new spec for the form and a simulation proof against `CodeInfo` |
| Unboxed or typed code | New specs: slot types, and a refinement theorem |

### Rules to keep the later stages possible

- **Contracts observe behaviour, not internals, by stage 3.** Today `spec.apply` interns the call tuple into
  the returned store (`EvalIr.antt:207-216`), and handles appear in values. This doesn't block #352: a
  cache hit that still interns the key (cheaply, with an index) leaves exactly the store the spec does,
  since interning a type already present doesn't grow it. It blocks engines that skip interning, or intern
  in another order. Compiled code that never builds the call tuple is one. So is an engine that interns its
  callees' types when it specialises a method, ahead of the spec's order, which renumbers handles. Those
  need RFC 03's observation relation (equality up to a renaming of handles), or dispatch on a list of
  argument types. Settle it before the first such engine (stage 3), and keep new theorems from M8 on
  stated over observable results where that costs nothing.
- **Fuel: decide its shape once, with #664.** Two shapes let a later engine fuse statements. (a) Charge
  only at back-edges and calls. Then the spec's `run_from_with` no longer decreases fuel on a forward step,
  so it needs a second measure (the statements left before the end), and `run_from-walk` must count steps
  apart from fuel. `Refines` keeps its "some `k`, every `f`" shape, so `lower-refines`' statement survives.
  (b) Keep one unit per statement, exactly. A fused block of `n` statements charges `n` at its entry, and
  falls back to the reference stepper when less than `n` is left. That keeps every theorem as it is, at
  the price of a machine state the slow stepper can resume at block boundaries. #664 already reshapes
  `run_from_with` (it returns the fuel left), so choosing now costs one restatement instead of two.
  Neither touches RFC 01: an abort is an abort wherever fuel is charged. With RFC 02's single run loop,
  one shared budget comes with the loop itself.
- **Split the budgets.** The CLI passes a practically unbounded budget (for example 2^62); conformance
  and fuzzing pass small ones. Prove fuel monotonicity (#346) so theorems read "for all sufficient fuel".
  A program that never ends then runs until it is killed, as it does in Julia (open question below).
- **The IR stays `CodeInfo`-shaped.** Derived forms are produced from it and never replace it. One
  `invoke` point for calls (#353).
- **Don't design around a native JIT.** Keep the seam as "another evaluator of a lower form", and ask the
  Rattle project whether a Wasm target or an "execute code meeting this x86 spec" primitive is planned.
  Stages 4–5 can also be *ahead of time*: emit specialised code, compile it with Rattle's verified
  backend, and link the interpreter in for `eval` and uncovered methods. The emitted code then needs its
  own proof that it refines the interpreter, generated or checked per output.
- **Julia's world age helps, inside method bodies.** A method body runs in a fixed world, so code compiled
  for that world stays valid while the frame runs, even across redefinition (measured above). So a
  compiler of method bodies needs invalidation *between* entries, not deoptimization *inside* a frame,
  and CoreJIT's hardest machinery isn't needed unless Verne speculates. Top-level code is different: a
  top-level loop sees each new method on its next iteration. Interpret top-level code, as Julia mostly
  does, or check the world at each top-level call. Binding partitions (`docs/design/world-age.md:44-50`)
  give globals the same per-world view.

### Frontier notes

- **No mechanized proof of a first-Futamura-projection compiler** (specialising a verified interpreter
  into a verified compiler) turned up in a few searches. Fallin and Bernstein's partial evaluator
  (arXiv 2411.10559, "Partial Evaluation, Whole-Program Compilation", the weval work) does it
  unverified: 2.17× on SpiderMonkey and 1.84× on PUC-Rio Lua, with correctness left to future work.
  *Abstract rechecked.* The practical form is a specialiser proved once to refine the interpreter, or
  translation validation per output.
- **SafeJIT** (Ebner, arXiv 2611.28436, November 2026, revised December): a small JavaScript engine with a
  speculating baseline JIT, inline caches, deoptimization and on-stack replacement, and a mark-sweep GC,
  proved in Lean 4 (iris-lean, over Sail models of RISC-V and x86-64) to "never crash, on any input". It
  claims safety, not functional correctness. *Abstract rechecked; the proof wasn't.* It is evidence that
  machine-level JIT proofs are now affordable, short of functional correctness.
- **What to compile first** (stage 4): method bodies whose slots and SSA values can all be typed `Int64`,
  `Float64` or `Bool` from the dispatch signature, calling only builtins, or callees whose dispatch on the
  inferred types resolves to one method. It needs a result-type table for builtins, a small forward
  dataflow with a soundness lemma, and a typed register form refined against `run_from`.

## Alternatives

- **Do nothing until T4.** Cheap now, but the contracts keep fixing internals as M8–M10 land, and the
  quadratic dispatch cost makes M11's prelude slow on day one. Stage 0 is a short stack of small PRs.
- **Speed up the code under today's contracts only** (stages 0–1, plus #352 with interning kept). Gets
  stage 0's factor of several, flat per-call costs, and a leaf cache. It stops at engines that skip
  interning or fuse statements without a fuel plan.
- **A plain reorder in `base_name`, `op_of(n) != 0` first.** Wrong: `Int64`, `Float64` and `Bool` would
  become unsupported values instead of types.
- **Fix only the per-type and per-method costs with stage 1 machinery** (indexes, per-function tables) and
  leave `bound` as it is. Per-function tables shrink the table factor, but `Core.kwcall` alone has 1,206
  methods, and each test still rescans the whole store. Hoisting `bound` is cheaper and comes first.
- **Design for a native JIT now.** Rattle can't execute generated code or target anything but x86-64
  Linux, so it would be designing against a facility that doesn't exist.
- **Truffle/Graal-style partial evaluation, or RPython meta-tracing.** The production routes, but neither
  is verified, and neither fits Rattle.

## Experiment

**Run in review** (2026-12-23; files in `docs/frontier/reviews/10/`, code in `spike:` commits on
`review/rfc-10`):

1. Built `verne` at O3, proved (`:verne.o3`) and unproved, and unproved dev and O3 binaries with
   `base_name` recognising builtins first (`fn_op(op_of(n))`), then with `bound` computed once per
   dispatch, then O3 with `whole_program`. Each spike printed the same as the shipped binary on all 70
   programs of `tests/conformance/run`.
2. Ran nested loops 400 × 1000, collatz to 10,000, `fib(25)` and the dispatch loop, 3–10 runs each per
   binary, with load averages recorded (4–16). Results are in Evidence above. Stage 0 is supported:
   8.3× and 8.5× on the loop kernels, 4.8× and 3.3× on the call-heavy ones. "Lookup dominates" is not
   refuted: the reorder gave 3.4–3.5× against the workaround's 4×.
3. Confirmed from `bazel aquery` and Rattle's rules that the proved binary is compiled at the dev preset,
   and measured the O3 verdict's extra cost (0.3 s).
4. Re-sampled with gdb (184 samples of collatz, 44 of nested), and sampled the reordered binary and two
   program-size probes. This found the quadratic dispatch cost.

**Run in the follow-up** (same day):

5. Profiled RFC 07's slice-A-shaped programs on the shipped binary, and prototyped stage 1's two indexes
   as spikes `c961b68` (the type store's) and `12af84d` (the globals'). Timed four program sizes under
   seven binaries, five interleaved rounds. Results are in "Stage 1 in detail": loading becomes linear,
   and `a3k` takes 0.26 s at O3.
6. Ran the many-functions sweep (0 to 2,000 functions; per-call cost with and without the `bound` fix,
   and with stage 1's indexes; results in Evidence).
7. Rechecked the dispatch cost on `main` at `b7dd902` with the 2,000-function probe, built from a clean
   export, and drafted quick fix 14.

**Left for the stage-0 PRs:** prove the name lemma (or the capital-letter variant) and the `bound`
precondition threading, and confirm that the proved builds keep the measured speed. The proved O3 build
already did, before the code changes.

## Decide by

- **Stage 0: now.** Cost: a short stack of small PRs, none changing a contract. It fixes a user-visible
  failure (loops over about 60,000 iterations), and removes a quadratic per-call cost before M7's
  remaining layers and M11's prelude add methods.
- **Stage 1: before M11's prelude in Julia,** which multiplies methods and types before any user code.
- **#664's restatement and the fuel shape: now,** before anyone implements the single budget at 1,000,000.
  The choice between back-edge charging and exact block charging goes into the same restatement.
- **The observation relation: before the first engine that skips or reorders interning** (stage 3). M8's
  first layer is where RFC 02 and RFC 03 are decided, which is the natural moment. #352 doesn't wait for it.
- **Stages 3–5: horizon.** The cost of deciding late is small, since the rules matter more than the speed.

## Open questions

- **Is there a target?** "Within 3× of `julia --compile=min`" is met by stage 0 on the loop kernels (2.0×
  and 1.2×), but not on `fib(25)` (4.2×) or the dispatch loop (3×). A better target also bounds
  per-call cost at a stated program size, such as the prelude's.
- **Should the CLI hang on a program that never ends,** as Julia does, with 2^62 fuel, or keep a large
  finite budget (say 10^10, minutes of work) and say "ran out of fuel"?
- **Should fuel stay visible in behaviour at all, or only in the theorems?**
- **Which fuel shape** (back-edges and calls, or exact per-statement with block charging) for #664?
- The draft asked whether a longer proof time for an `o3` binary was acceptable in presubmit. Answered:
  `o3` changes only the verdict, which took 0.3 s longer.

## Related proposals

- **RFC 01, honest outcomes:** running out of fuel becomes an abort that no handler catches. Where fuel is
  charged doesn't change that, and the fuel shape here doesn't change RFC 01.
- **RFC 02, the machine:** frames, roots, handlers and effects as data, before M8. Its explicit frame stack
  is stage 2 here, and the precondition for any engine that suspends or resumes a run. Its single run loop
  makes one fuel budget true by construction; its fuel item should name the two shapes above.
- **RFC 03, a heap that never collects, behind state interfaces:** its observation relation (`agrees`) is
  what a faster engine below the spec is proved against, instead of equality with the spec's internals.
  This review narrows when it is needed: before engines that skip or reorder interning, not before #352.
- **RFC 05, stage B types:** the `bound` hoist touches `is_subtype` and `fast.rt`. Whatever replaces the
  decision procedure should not rescan the store per question.
- **RFC 07, staged top level:** top-level code sees new methods within one statement (world-age probe
  above), which matters for any compiled form of top-level code.

**Corrections to the quick fixes** (recorded here, not in their files):

- **04 (#664's text):** right that the text is stale. "Stops any program after roughly half a second" is
  0.3 s on the shipped binary and 0.04 s after stage 0. It should also say that the restatement chooses
  the fuel shape (back-edges and calls, or exact per-statement with block charging).
- **05 (loop out of fuel):** confirmed (Julia prints `5000050000`; verne runs out). Its loop runs out at
  66,666 iterations, 15 statements each, so the title's "100,000" holds but the cap is lower. "Done when"
  should add that a program that never ends then runs until killed, and that this is intended.
- **06 (`base_name` order):** "The two namespaces don't overlap" is wrong: `Int64`, `Float64` and `Bool`
  are in both (`eval/src/builtins.rt:376-384`), and the fix must test `fn_op(op_of(n))`. Measured: 3.5× on
  nested at the dev level (the "done when" asks for 3×), and 8.3× with `o3`. "About 77% of run time" is
  about 71% on more samples. It cites the nested benchmark for the 77%, which came from collatz.
- **07 (`o3`):** measured 1.8–2.0× on the four kernels, with 0.3 s more verdict time. The question about
  the libraries' O3 objects is answered: a verdict reads no object and compiles everything at the binary's
  level.
- **A new quick fix,** now drafted as `quick-fixes/14-dispatch-rescans-type-store.md` (the follow-up
  allowed this one file outside the RFC): `bound` once per `dispatch`, with the 2,000-function probe as
  the test. It still applies at `b7dd902`. The quick-fix README's table doesn't list it yet.

## Would become

Stage 0 as a short stack under T4 (#243): `o3` on `verne`; builtins recognised first, with the name lemma;
`bound` once per dispatch (quick fix 14); `op_of` once per builtin call; the CLI budget (quick fix 05); a
`tests/bench/` set with a program-size sweep, feeding #121. #664 restated with its fuel shape (quick fix 04).
Stage 1 as an issue due before M11's prelude (#30), in two PRs: interning through a hash index on the store,
and an index on Main's globals (the spikes' shape, with the invariants above). #352 annotated: a cache that
keeps interning is equal to today's spec. The observation rule folded into #353.

## Follow-up work

This RFC is complete when stages 0 and 1 are proved and timed as proved builds, and the two questions it
leaves to measurement (a third stage-1 PR, and the cost of each fuel shape) have numbers.

1. [ ] **Build `verne` at O3.** Set `o3 = True` on `rattle_binary(name = "verne")` in `cli/verne/BUILD.bazel`,
   in place of the spike's second target `verne.o3`. The spike's `verne_unproved` and `verne_o3_unproved`
   serve the timings; ship them only if item 4's runner needs them.
   - Starts from: `b58c030` (`spike: verne at O3 (proved) and unproved dev and O3 targets, for RFC 10's timings`).
   - Forecast: one line. The review measured 1.8–2.0× on the kernels, and 0.3 s more verdict time
     (5.3 s → 5.6 s).
   - **Done when:** `bazel build //crates/verne/cli/verne:verne` proves it, and `bazel aquery` shows `-O3` on
     its verdict.
2. [ ] **Recognise a builtin's function before the type names, proved.** `base_name` (`eval/src/eval.rt:136`
   at `4b500b9`) tests `fn_op(op_of(n))` before `type_value`, and `e.base_name` (`eval/specs/Eval.antt:91`)
   stays as it is. The lemma: no name with `fn_op` has a `type_value`. The other form keeps the order and
   lets `type_value` (`types/src/type_of.rt:159`) return `None` early when a name's first byte isn't an ASCII
   capital, with a lemma over the 36 table entries and its five special names. Take whichever proves with
   less. At `4b500b9` there are 48 operations and 56 operation names; the only capitalised ones, `Float64`,
   `Int64` and `Bool`, are operations 28–30, which `fn_op` excludes, so the first lemma still holds.
   - Starts from: `493117c` (`spike: base_name recognises a builtin's function before the type names (unproved)`).
   - Forecast: the RFC's "small: one finite lemma about names". **[inferred]** Under 100 lines, two or three
     cycles of `eval`.
   - **Done when:** `bazel build //crates/verne/eval` proves it; a planted `op_of(n) != 0` test in place of
     `fn_op` is refused; `reviews/10/probes/vals.jl` prints `Int64`, `Float64` and `Bool` as types; every
     program in `tests/conformance/` prints the same as on `main`.
3. [ ] **Compute `op_of` once per builtin call.** Pass the operation, not the name, from `base_name` through
   `run_builtin` (`eval/src/reflect.rt`) to `call` and `call_inner` (`eval/src/builtins.rt`). The review
   counted about five `op_of` calls per builtin call. No spike was built.
   - Starts from: nothing on the branch.
   - Forecast: no contract changes (the table above), worth "about a tenth of the post-reorder profile". No
     size forecast. **[inferred]** Where a spec function takes the name, the threaded function gets
     `requires { k ≡ b.op_of n }`; under 150 lines, two or three cycles of `eval`.
   - **Done when:** `bazel build //crates/verne/eval` proves it, and the RFC states collatz's time and
     `op_of`'s sampled share before and after.
4. [ ] **Add the benchmark set.** `tests/bench/` holds the four kernels (from
   `docs/frontier/research/probes/perf/`), the program-size probes and the many-functions sweep
   (`reviews/10/probes/gen.py`), and the slice-A programs (`reviews/10/probes/slice_a.py`). One runner times
   them under `verne` and `julia +1.14.0-rc1 --compile=min`, interleaved, and prints medians. It feeds #121.
   - Starts from: the review's scripts (`reviews/10/bench.sh`, `sweep.sh`, `slice.sh`, `summ*.py`); no
     `spike:` commit.
   - Forecast: none in the RFC. **[inferred]** Half a session, no proofs. The runner goes in
     `tools/typescript/src/` with a test and a row in `tools/README.md`, since new tools move to TypeScript
     (#829).
   - **Done when:** one command runs the set and prints a median per program and binary, and presubmit's
     static checks pass on the new files.
5. [ ] **Time stage 0 as a proved build.** With items 1–3 and quick fix 14 on `main`, build `:verne` proved
   at O3, and rerun the kernels, the size probes and the many-functions sweep through item 4.
   - Starts from: items 1–3.
   - Forecast: the review's unproved numbers: 3.3–8.5× on the kernels, and 61 µs a call with 2,000 functions
     defined (linear, 30 ns per function). Before the code changes, the proved O3 build was 0–4% slower
     than the unproved one.
   - **Done when:** the RFC's Evidence states the proved build's numbers beside the spikes', with load
     averages, and every conformance program prints the same as on `main`.
6. [ ] **Prove the type store's index.** `Defs` gains `ix`, buckets of handles keyed by a hash of the node,
   as a field with a ghost invariant, left out of `pr.Defs`'s model. The invariant: every handle below
   `ix.len` is in the bucket of its node's hash, and each bucket lists handles below that length, ascending.
   `find_ix ≡ find` follows from `same_node a b → node_hash a ≡ node_hash b`. `sig_of`
   (`eval/src/define.rt`) and `call_type` (`eval/src/eval_ir.rt`) intern through it. On `main`,
   `typeof_value` has gained `Symbol` and `Ref` arms, so the spike's copy of it (`typeof_value_ix`) is
   redone.
   - Starts from: `c961b68` (`spike: interning through a hash index on the type store (unproved)`).
   - Forecast: for both indexes, the RFC's "a few hundred lines of list lemmas, and `wrapping_mul`'s
     specification modulo 2^64", one PR each. **[inferred]** Four to six cycles of `types` and `eval`.
   - **Done when:** `bazel build //crates/verne/types //crates/verne/eval` proves it with no contract and no
     model changed, and these planted bugs are refused: a catch-up that skips a node, a rebuild that drops a
     handle, and a bucket scan that returns a handle without comparing nodes.
7. [ ] **Prove the globals' index.** `Process` gains `gix`, buckets of global places keyed by a hash of the
   name, with the same invariant over the names' bytes, left out of `pr.Process`'s model. A lookup also
   scans the globals past `gix.len`, so a global added by another path (`reval`'s `assign`) is still found.
   Prove `find_ix ≡ find` in `eval/src/process.rt`, and use it in `read_global`, `store`, `declare_stmt`,
   `define_stmt`, `new_type` and `declared_type` (`eval/src/eval_ir.rt`). `Process` gained `heap` on `main`
   (#818), so the port redoes the struct and its ghost model.
   - Starts from: `12af84d` (`spike: Main's globals looked up through a hash index (unproved)`).
   - Forecast: within item 6's few hundred lines. **[inferred]** Three to five cycles of `eval`.
   - **Done when:** `bazel build //crates/verne/eval` proves it with no contract and no model changed, with
     item 6's three kinds of planted bug refused here too, and the review's probes and the slice-A programs
     print the same.
8. [ ] **Time stage 1 as a proved build.** Rerun the slice-A table and the many-functions sweep on proved
   builds, at O3 and at the dev level.
   - Starts from: items 5–7.
   - Forecast: the spikes' numbers: `a3k` 0.26 s at O3 and 0.61 s at the dev level, `a_quad` 1.12 s, and
     56 µs a call at 2,000 functions (27 ns per function). RFC 07 forecast "well under a second" for a
     slice-A load.
   - **Done when:** "Stage 1 in detail" states the proved builds' numbers beside the spikes'.
9. [ ] **Find what keeps per-call cost growing, and decide on a third PR.** Build, unproved, per-function
   method tables, or an index on the shared table by the function's declaration (`dispatch/src/lib.rt`,
   `eval/src/define.rt`), and carry `apply`'s `well_formed` recheck (`eval/src/eval_ir.rt:468` at `4b500b9`)
   as an invariant. Rerun the sweep. This is the part of stage 1 the review's spike didn't do. If the sweep
   goes flat and the choice is a third PR, prove it in the indexes' shape: the shared table stays the
   model, and the per-function lists are an index left out of it.
   - Starts from: nothing on the branch.
   - Forecast: the RFC extrapolates the shared table's walk to about 0.75 ms a call at Base's 27,500
     methods; `well_formed` took 12% of the 2,000-struct profile. No size forecast. **[inferred]** The spike
     is half a session. A proof is the size of one index, plus a lemma that another function's entries
     never apply.
   - **Done when:** the RFC states the sweep with this spike (flat or not, and the cost of a call at 2,000
     functions), and records the third-PR choice with that evidence. If adopted,
     `bazel build //crates/verne/dispatch //crates/verne/eval` proves it, with planted bugs refused.
10. [ ] **Size the two fuel shapes, as a spike.** Restate the spec's `run_from_with`
    (`eval/specs/EvalIr.antt`) to charge fuel only at back-edges and calls, and count what `run_from-walk`
    (`eval/lemmas/Walk.antt:38`) and `lower-refines` (`lower/proofs/Refine.antt`) then need. The other shape,
    one unit per statement with whole blocks charged at once, changes no theorem today. Skip this item if
    #664 or RFC 02's follow-up has settled the shape first.
    - Starts from: nothing on the branch. **[inferred]** RFC 02's spike `1225a5d`, which restated
      `lower-refines` over a stack machine, is the nearest model.
    - Forecast: none. The review found the first shape "isn't free": a second measure in `run_from_with`, a
      restated `run_from-walk`, and `Refines`' statement surviving. **[inferred]** Half a session, three to
      five cycles, of which `lower`'s are the slowest.
    - **Done when:** a `spike:` commit, not for `main`, holds the restatement, and the RFC states the lines
      changed per file and whether `lower-refines` still checks.

**Depends on:** quick fix 14 merged on `main` (being proved on `fix/dispatch-bound-once`). Items 5, 8 and 9
measure with it, and item 9 changes its file, `dispatch/src/lib.rt`. Items 1–4, 6 and 7 don't need its code.
Quick fixes 04 and 05 (#664's text and the CLI's budget) stay quick fixes, and aren't done here. #740 is still
landing in `eval/src/eval_ir.rt`, `process.rt`, `reflect.rt`, `builtins.rt` and `define.rt`, so each port is
resolved against its latest layer; nothing here waits for it to finish.

**Touches:**
- `cli`: `cli/verne/BUILD.bazel`.
- `eval`: `eval/src/eval.rt`, `eval/src/builtins.rt`, `eval/src/reflect.rt`, `eval/src/define.rt`,
  `eval/src/eval_ir.rt`, `eval/src/process.rt`; proofs in `eval/proofs/Eval.antt` or `BaseNames.antt` (the
  name lemma), `Builtins.antt`, `Reflect.antt`, `Define.antt`, `EvalIr.antt` and `Process.antt`
  **[inferred: which proof files]**. Specs: `eval/specs/Builtins.antt` and `Reflect.antt` only if item 3
  restates a function over the operation **[inferred]**; no model changes.
- `types`: `types/src/lib.rt` (the index, `find_ix`, `intern_ix`), `types/src/normal.rt` (`tuple_of`),
  `types/src/type_of.rt` (`typeof_value`, and `type_value` if item 2 takes the capital-letter form);
  proofs in `types/proofs/Lib.antt` or a new `types/proofs/Index.antt`, `Normal.antt` and `Typeof.antt`
  **[inferred: which proof files]**. No spec changes.
- `dispatch` (item 9): `dispatch/src/lib.rt`, `dispatch/lemmas/Dispatch.antt`, and `eval/src/closest.rt`
  and `eval/src/ambiguity.rt`, which read the shared table **[inferred]**. `eval/specs/EvalIr.antt` only if
  `apply`'s `wf_from` test is dropped rather than proved always true.
- Item 10, a spike only: `eval/specs/EvalIr.antt` (`run_from_with`), `eval/lemmas/Walk.antt`,
  `lower/proofs/Refine.antt`, `eval/src/eval_ir.rt` (`run_from`).
- New: `tests/bench/`; a runner in `tools/typescript/src/` and its row in `tools/README.md` **[inferred]**.

## Review: claims checked

Against `7f00e9a` and Julia 1.14.0-rc1, 2026-12-23. "Measured" means rerun in review; files in
`docs/frontier/reviews/10/`.

| Claim (draft) | Verdict | Evidence |
|---|---|---|
| Verne 2.42 s / 18.6 s / 0.95 s on nested, collatz 30,000, `fib(25)`; Julia `--compile=min` 0.18 / 1.96 / 0.08 s | confirmed | Measured nested 2.49 s (median 2.65), `fib` 1.00 s; Julia 0.15 / 0.06 s user (0.18 / 0.08 wall). Collatz rerun at 10,000: 5.88 s against 0.58 s |
| About 10–20× behind Julia's interpreter mode | confirmed | 16.6×, 10.1×, 20×, 10× on nested, collatz, `fib`, dispatch |
| 2,400–9,000× behind compiled Julia | not rechecked | perf report only |
| 2–3 million IR statements per second, estimated from Julia's lowering | confirmed | Measured with Verne's own count (fuel): 17 statements an iteration of `loop.jl`, about 3.5 M/s shipped, 28 M/s after stage 0 |
| Loops scale linearly (collatz 10k→30k: 3.37× steps, 3.33× time) | not rechecked | perf report |
| Base report: 50,000-iteration loop over two globals, 0.23 s | partly | Not rerun as such; `loop.jl` at 50,000 takes 0.24 s shipped (`results/`) |
| `perf` blocked; gdb sampling, 94 samples of collatz | confirmed | `agg.py` on `research/probes/perf/out/r_collatz_10000.jl.samples`: 94 samples |
| 77% of samples in `base_name` inclusive; `types::builtin` 46%, `named` 14% self | confirmed, but high | 76.6% / 45.7% / 13.8% in the kept samples; 65.6% in 90 new ones; pooled 71% (CI ≈ 64–78%); removing the lookup saved 70–71% (measured) |
| `read_global` scans Main's globals, then calls `base_name` (`eval.rt:134`) | confirmed | `eval/src/eval_ir.rt:178-190`; `base_name` at `eval/src/eval.rt:134` |
| `base_name` asks `type_value` (`eval.rt:143`) before `op_of` (`eval.rt:146`) | confirmed | `eval/src/eval.rt:143`, `:146` |
| `named` loops over 35 declarations, `builtin(i)` allocates each name | confirmed | `types/src/type_of.rt:140-152`, `types/src/builtins.rt:11`, `types/src/lib.rt:150-170` |
| `op_of` called up to three times (`reflect.rt:105`, `builtins.rt:1724-1738`) | partly | About five times per builtin call: twice in `base_name`, in `run_builtin`, `call` and `call_inner` |
| Workaround (`P = +` etc.) 2.41–2.52 s → 0.59–0.62 s, 4× | confirmed | Measured 2.49 s → 0.67 s (`glob_alias.jl`), 3.7–4.0× |
| Reorder needs only a disjoint-names lemma ("very small") | **wrong** | `Int64`, `Float64`, `Bool` are both (`eval/src/builtins.rt:376-384`); the lemma must be "no `fn_op` name is a type's" (`builtins.rt:174-178`) |
| Per-type cost about 50 ns per declared type per call | confirmed | Measured 58 ns (shipped), 25 ns (stage 0) |
| …caused by `apply`'s interning and `well_formed` over the whole store | partly | 2,000-struct profile: intern 26%, dispatch 49%, `well_formed` 12%, globals scan 9% |
| Spec's `apply` tests `wf_from` (`EvalIr.antt:215`) | confirmed | `eval/specs/EvalIr.antt:215` |
| Per-method cost about 270 ns per method per call (1 / 9 / 27 methods: 0.05 / 0.08 / 0.12 s) | partly | 0.05 / 0.11 / 0.13 s measured (too short to fit); misses the quadratic: 125 → 1,000 functions is ×4 per doubling, 97% in `bound` (`types/src/subtype.rt:434-456`) |
| `dispatch` scans one table shared by all functions, `is_subtype_fast` on each (`dispatch/src/lib.rt:142`) | confirmed | `dispatch/src/lib.rt:85-97`, `:142-153`; `fast.rt:184` falls back to `is_subtype` |
| 10,000 reads of the last of 100 / 1,600 / 6,400 globals: 0.05 / 0.18 / 0.90 s | confirmed | Measured 0.05 / 0.20 / 1.07 s |
| A loaded Base: `Core.kwcall` 1,206, `iterate` 288, `show` 258 methods | confirmed | Julia 1.14.0-rc1: `1206 288 258`; 27,541 methods in `Core.methodtable` |
| A call would then cost about 100 µs | **wrong** | Quadratic: about a second per call on the shipped binary; milliseconds with `bound` hoisted |
| `FUEL = 1000000` per top-level statement (`cli/src/lib.rt:35`, `cli/specs/Lib.antt:74-75`) | confirmed | Both lines |
| A callee starts with the caller's remainder | confirmed | `eval_ir.rt:929`, `:602-620`; `EvalIr.antt:494-501` |
| A single loop of about 100,000 iterations runs out of fuel | partly | It does at 100,000 and 200,000 (measured), but the cap is 58,823–66,666 iterations for minimal loops |
| #664's text says callees get `2³²` | confirmed | `gh issue view 664`: "`spec.call_fuel` = 2³²" |
| `runner` gives a body "the caller's left (#664)" (`EvalIr.antt:496-497`) | confirmed | `eval/specs/EvalIr.antt:494-501` |
| One shared budget at 1,000,000 stops any program after about 0.5 s | partly | 0.3 s on the shipped binary, 0.04 s after stage 0 (measured) |
| No `o3` in `cli/verne/BUILD.bazel` | confirmed | `7f00e9a` and `origin/main` |
| "A binary gets a dev build, or with `o3 = True` the fastest code" (`rules.bzl:12`) | confirmed | `rattle/bazel/rules.bzl:12` |
| So the proved binary is probably dev level | confirmed | `bazel aquery`: verdict without `-O3`; `rules.bzl:179`, `:246`; `backend/README.md:56` |
| `o3` changes no contract: backends share one theorem | confirmed | `rattle/compiler/backend/README.md:10`; all 70 conformance programs identical |
| Rattle: one target (`REFERENCE.md:44`), no `asm!`/`core::arch` (`:520`), no `mmap`/`mprotect` (`:521`), no Wasm | confirmed | Those lines; no "wasm" in Rattle's docs or README |
| `Value` is a tree; every read clones; 11 ns per element of an 800-tuple | partly | Clone confirmed (`eval_ir.rt:160-164`); slope not reproducible here (≈4 ns, noisy) |
| `spec.apply` interns the call tuple into the returned store | confirmed | `eval/specs/EvalIr.antt:207-216` |
| A cache hit that skips interning isn't equal to the spec | confirmed, but narrower | True for a hit that skips it; a hit that keeps interning (indexed) is equal, and interning a present type doesn't grow the store |
| Fuel counts statements | confirmed | `EvalIr.antt:475-487` |
| Charge fuel at back-edges and calls only (cost implied small) | partly | Needs a second measure in `run_from_with` and a restated `run_from-walk` (`eval/lemmas/Walk.antt:38`); `Refines`' shape survives (`lower/proofs/Refine.antt:5022-5026`) |
| World age: a frame runs in a fixed world | partly | True of method bodies; false of top-level code (`probes/world.jl`: `(1, 1, 2)`, then `1`, `2`) |
| SPEC: speed a non-goal, room for a JIT a horizon goal | confirmed | `docs/SPEC.md:38`, `:26` |
| M11 is "the prelude in Julia (#30)" | partly | M11 is modules and the CLI, including the prelude and a REPL (`docs/SPEC.md:255`) |
| weval: 2.17× SpiderMonkey, 1.84× Lua, unverified (arXiv 2411.10559) | confirmed | Abstract: those numbers; correctness as future work; venue not on the abstract page |
| SafeJIT (arXiv 2611.28436): baseline JIT, inline caches, GC, Lean 4, never crashes | confirmed | Abstract: also deoptimization and OSR, iris-lean over Sail RISC-V and x86-64, "never crash" |
| A longer proof time for an `o3` binary | answered | Verdict 5.3 s dev, 5.6 s O3; crate proofs unchanged |
| "Within 3× of `--compile=min`" reachable? | partly | Stage 0 reaches it on nested (2.0×) and collatz (1.2×), not `fib` (4.2×) or dispatch (3×) |

**Follow-up** (2026-12-23, the same session): stage 1 and the sweep at `7f00e9a`, the dispatch cost
rechecked at `b7dd902`.

| Claim | Verdict | Evidence |
|---|---|---|
| RFC 07's review: defining grows about fourfold per doubling on slice-A-shaped programs | confirmed, but mixed | Half of that growth is the 20 calls at the end, which dispatch with `bound` rescanned per entry (54% of `a_dbl`'s samples). The rest is interning signatures by linear search (`types::find` from `sig_of`, 26% without the calls) and scans of Main's globals |
| RFC 07's review: with defining linear, a slice-A load takes well under a second | confirmed (spike) | `a3k`: 1.42 s shipped; 0.61 s at the dev level and 0.26 s at O3 with stage 0 and both indexes |
| RFC 07's review: stage 1 means indexed globals and per-function method tables | partly | For loading, indexed interning and indexed globals are enough (`define` doesn't scan the table); per-function tables matter per call |
| Stage 1's gate: "the size probes go flat" | met for loading; per call, see the sweep | `a_quad` defines in about 0.07 s with both indexes; per call, linear after the `bound` fix (27 ns per function with the indexes) rather than flat, until per-function tables |
| The `bound` rescan is still on `main` | confirmed | At `b7dd902`, `subtype.rt`, `fast.rt`, `dispatch/src/lib.rt` and `ambiguity.rt` are unchanged from `7f00e9a`; `fns_2000.jl` takes 131.9 s on the shipped build and 2.28 s with the hoist applied (dev level, unproved); all 89 conformance programs print the same |
