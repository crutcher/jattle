> **Research report, stream "perf".** Written 2026-12-23 by a Sonnet research agent, read-only against `main` at `7f00e9a`, and kept as written. Claims marked **[memory]** or **[inferred]** were not checked. The proposals in `../rfcs/` say which claims were rechecked. Paths into the agent's scratch folder now live under `probes/perf/`, scripts only: large outputs and downloaded papers were left out.

# Verne: performance and a JIT path under refinement

Date: 2026-12-23. Repo at `7f00e9a`. Claim marks: unmarked means I read it in the cited source, page or tool output; **[memory]** is from my own knowledge, not reopened; **[inferred]** is my own conclusion.

## Summary

- Verne is about **10-20x slower than Julia's own non-compiling mode** and **2,400-9,000x slower than compiled Julia** on small CPU-bound programs.
- About three quarters of the time in a sampled run goes into one avoidable thing: each read of a name such as `+` or `%` first searches all 35 builtin type declarations, building each one. A workaround inside the Julia program made a benchmark **4x faster**.
- The `verne` binary is built without `o3 = True`, so its final compile is probably at Rattle's dev level **[inferred]**.
- A top-level loop or a single function loop of about 100,000 iterations **fails** with "verne ran out of fuel".
- The far-out problems are not speed today. They are three decisions that later stages depend on: what the contracts observe (type-store handles, fuel), where control state lives (Rattle's native stack), and whether Rattle can ever run generated code (it cannot today).

## 1. Where Verne stands

### What exists and what is planned

- A tree-walking evaluator over a `CodeInfo`-like IR (`crates/verne/eval/src/eval_ir.rt`), proved equal to `specs/EvalIr.antt`.
- `SPEC.md` lists "Speed that competes with Julia's compiled code" as a non-goal and "Room for a JIT" as a horizon goal.
- Planned: #243 (T4 Performance) with #121 (benchmarks against Julia), #122 (faster `Nat`), #125 (bench library); #352 (leaf dispatch cache proved equal to search); #353 (`MethodInstance`/`CodeInstance` and an `invoke` seam, any backend "refines `Interpret`"); #664 (one fuel budget per run); #644 (`is_subtype_fast` takes minutes on some inputs); #101 (horizon).
- #344 (ideas 7 and 8) already recommends: a declarative dispatch spec, a plain search, then cache layers proved equal to it; and Julia's `invoke` entry point as the JIT seam. It also says to reserve a handler stack and that M10 "needs an explicit stack". This report builds on that.
- I found no issue for `o3`, for the builtin-name lookup cost, or for output streaming (searches for "o3" and "performance OR slow OR builtin lookup" only; not exhaustive).

### Measurements

Binary `bazel-bin/crates/verne/cli/verne/verne`, against `julia +1.14.0-rc1 --startup-file=no`. All under `nice -n 19 taskset -c 16-31` on a loaded machine (load average 6-12), mostly single runs, so read them as ±20% or worse. Julia startup is about 0.03 s.

| Program | Verne | Julia `--compile=min` | Julia default, same size |
|---|---|---|---|
| nested loops, 400 x 1000 | 2.42 s | 0.18 s | 0.05 s (all startup) |
| collatz summed to 10,000 | 5.59 s | 0.60 s | 0.05 s |
| collatz summed to 30,000 | 18.64 s | 1.96 s | 0.05 s |
| fib(25) | 0.95 s | 0.08 s | 0.04 s |

`--compile=no` gave the same as `--compile=min` (collatz 10,000: 0.61 s).

Compiled Julia was too fast to time at those sizes, so I timed larger ones in-process, after warm-up, with `Ref` arguments to stop constant folding:

| Kernel | Julia compiled | Per unit, Julia | Per unit, Verne | Ratio |
|---|---|---|---|---|
| nested, 4e7 inner iterations | 0.030 s | 0.75 ns | 6.0 us per iteration | ~8,000x |
| collatz to 1e6 (131M steps) | 0.093 s | 0.71 ns | 6.6 us per step | ~9,000x |
| fib(32) (7.0M calls) | 0.0117 s | 1.7 ns | 3.9 us per call (fib 25) | ~2,400x |

- Verne runs roughly **2-3 million IR statements per second** **[inferred]** (statement counts per iteration estimated from Julia's `code_lowered`, not from Verne's IR).
- Time grows **linearly** with N for loops: collatz 10,000 to 30,000 is 3.37x the steps and 3.33x the time.
- A multiply-dispatched loop (`g(i) + g(1.5) + g(true)`, 30,000 iterations) took 0.31 s, about 10 us per iteration.

### Where time grows with program size

| Probe | Result | Reading |
|---|---|---|
| 20,000 calls with 2 / 200 / 1,000 / 2,000 unrelated `struct` declarations | 0.11 / 0.32 / 1.12 / 2.17 s | about **50 ns per declared type per call** |
| 10,000 calls to a function with 1 / 9 / 27 methods | 0.05 / 0.08 / 0.12 s | about **270 ns per method per call** |
| 10,000 reads of the last of 100 / 1,600 / 6,400 globals | 0.05 / 0.18 / 0.90 s (includes parsing) | linear scan |
| a tuple nested one deeper each iteration, 200 / 400 / 800 | 0.02 / 0.10 / 0.64 s | worse than quadratic |
| recursion depth 25k / 50k / 99k | 0.16 s 80 MB / 0.45 s 160 MB / 1.20 s 315 MB | ~3 KB per level; time slightly superlinear |

With thousands of types and hundreds of methods per generic function (a loaded `Base`), a single call would cost on the order of 100 us **[inferred]** by extrapolation.

### Failures found on the way

- `while i < 100000` in one function, and `for i in 1:200000` at top level, end with `verne ran out of fuel`. `cli/specs/Lib.antt:74-75` sets `fuel = 1000000`. In `run_from` (`eval_ir.rt`) each frame decrements by one per statement, and a callee starts with the caller's remainder (`step(.., f - 1)`); the caller does not pay for the callee's steps. So total work is unbounded (fib runs), but any single loop is capped. #664's text says callees get 2^32, which no longer matches the code **[inferred: stale]**.
- A program that prints and then loops prints only when it ends: `cli/src/session.rt` `ran` collects all of stdout into one `Effect::Write` after the run.

### Where the time goes

`perf` is blocked (`perf_event_paranoid = 4`), so I sampled with gdb (scripts in this folder: `samp.sh`, `agg.py`). The collatz run gave 94 samples, so the shares are approximate:

- `types::builtin` 46% self, `types::type_of::named` 14% self.
- `eval::eval::base_name`, reached from `read_global`, **77% inclusive**.
- Allocator, `op_of`, `lexer::scan::same` and vector resize make up much of the rest; `eval_ir::step` itself is 2%.

The path for `n % 2` is:

1. `user_call` reads `Global(Main, "%")`.
2. `read_global` scans globals linearly, finds nothing, and calls `base_name` (`eval/src/eval.rt:134`).
3. `base_name` asks `type_value` before `op_of`. `named` (`types/src/type_of.rt:140`) loops over `COUNT = 35` declarations, and `builtin(i)` (`types/src/lib.rt:150`) allocates each one's name.
4. `builtin_of` yields the name again, then `run_builtin` calls `op_of` (a chain of byte comparisons) up to three times (`reflect.rt:105`, `builtins.rt:1724-1738`).

Experiment with no rebuild: binding `P = +; L = <; R = %; T = *` as Main globals makes `read_global` find them before `base_name`. The nested benchmark went from **2.41-2.52 s to 0.59-0.62 s** (three runs each). So the lookup alone is about 4x on this program.

Other per-call costs, from reading the code:

- `apply` (`eval_ir.rt`) clones all arguments into a tuple, interns its type by linear search (`types::intern`), then runs `well_formed` over the **whole store** on every call (`types/src/lib.rt:227`). This explains the per-type cost above.
- `dispatch` (`dispatch/src/lib.rt`) scans every entry of **one table shared by all functions**, running `is_subtype_fast` on each live one, then does an all-pairs `wins`.
- `Value` is a tree with no sharing: every slot or SSA read clones it. `Value::Function` and `Value::Type` carry byte vectors, so reading one allocates. Reading an 800-tuple costs about 11 ns per element.
- `run_callee` allocates two new vectors per call.

### Which fixes keep the contract, and which need new specs

| Fix | Contract change? |
|---|---|
| `o3 = True` on the `verne` binary | None. Rattle's backends share "one theorem" (`compiler/backend/README.md`) |
| `builtin_of`/`op_of` before `type_value`, or a byte-compare over the name table without building `Decl`s | Same contract; a small lemma (names are disjoint, or the new scan equals `named_from`) |
| `op_of` once per call | Same |
| Carry `WellFormed store` as an invariant in place of rechecking | The spec's `apply` tests `wf_from` (`EvalIr.antt:215`); prove it always true and keep the spec, or drop it |
| Index globals and interning by hash | Same contracts over the list model, plus an index invariant (whether Rattle's `HashMap` has usable contracts is unverified) |
| Per-function method tables, leaf cache (#352) | Cache proved equal to search; but see risk 1 |
| Resolved IR (builtin codes, binding indices, pre-decoded operands) | A new spec for the form and a simulation proof against `CodeInfo` |
| Unboxed or typed code | New specs: types of slots, and a refinement theorem |

## 2. The frontier

### Verified JITs

- **Myreen, "Verified just-in-time compiler on x86" (POPL 2010)** [memory for content; URL below]: a verified JIT for a small bytecode, down to x86 machine code, with self-modifying code in the logic.
- **Flückiger et al. (POPL 2018)** argue that speculation is easy to reason about when assumptions are explicit in the IR (the `sourir` IR, with deoptimization).
- **CoreJIT (Barrière, Blazy, Flückiger, Pichardie, Vitek, POPL 2021)** proves speculation and deoptimization correct in Coq, up to an IR; it stops short of native code.
- **Barrière, Blazy, Pichardie (POPL 2023)** add native code generation by reusing CompCert's backend and proofs inside the JIT, with a method for reasoning about the impure parts that cannot be written in Coq.
- **SafeJIT (Ebner, arXiv 2611.28436, Nov 2026; abstract page only, not peer reviewed as far as I know)**: a small JavaScript engine with a speculating baseline JIT, inline caches, OSR and a mark-sweep GC, proved in Lean 4 (iris-lean) over Sail RISC-V and x86-64 models. The stated guarantee is that the executables **never crash**, not functional correctness. It is the closest existing evidence that machine-code-level JIT proofs are now affordable, and also shows that the functional-correctness version is a step further.

### Interpreter to compiler (Futamura)

- Truffle/Graal (partial evaluation of AST interpreters) and RPython (meta-tracing) are the production routes **[memory]**; neither is verified.
- **weval (Fallin and Bernstein, PLDI 2025, arXiv 2411.10559)** partially evaluates an interpreter in SSA form to compile guest functions ahead of time, without profiling: 2.17x on SpiderMonkey, 1.84x on PUC-Rio Lua. It claims no proof; correctness appears as motivation and future work (abstract).
- My searches found **no mechanized proof of a first-Futamura-projection compiler** from a verified interpreter. That is an absence in a few searches, not proof that none exists. Treat "specialize the proved evaluator into a proved compiler" as open research.
- A practical weaker form is well understood: write a specializer as an ordinary program and prove **once** that its output refines the interpreter; or check each output (translation validation) **[memory]**. In Verne the "output" can be a data structure run by a second, tighter evaluator, which needs no executable memory at all.

### Cheap compilers and WebAssembly

- **Copy-and-patch (Xu and Kjolstad, OOPSLA 2021)** builds baseline code from precompiled stencils **[memory]**. I found no verified version.
- **CertiCoq-Wasm (CPP 2025)** is a verified Wasm backend proved against WasmCert-Coq. Cranelift's instruction selection has partial verification (Crocus, ASPLOS 2024). CakeML is a verified ML compiler with several native targets; Jitk verifies an in-kernel JIT for BPF **[memory]**.
- **Rattle targets x86-64 Linux only** (`REFERENCE.md:44`: "That is the only target so far"). I found no mention of WebAssembly in `rattle/docs`, the compiler folder or the README (grep). So neither "Rattle to Wasm" (portability) nor "Verne to Wasm in the browser" exists or is announced there.
- Rattle does have assets: its own x86-64 backend written in Rattle and verified, and an AnTT and Lean x86 model (`x86-model/`, with a small verified compiler demo in Lean).
- Rattle lacks what a JIT needs: no `asm!` or `core::arch` (`REFERENCE.md:520`), no `mmap` in `os::linux` (`docs/GUIDE.md:278`), and FFI takes contracts as axioms with no theorem over the executable (`GUIDE.md:280`).

### Julia's performance model

- Julia compiles per concrete argument signature; speed depends on **type stability** (Pelenitsyn et al., OOPSLA 2021 define stability and groundedness and prove a compiler correct on a model).
- Inference limits are small constants: `max_methods = 3`, `max_union_splitting = 4`, `max_apply_union_enum = 8` (`julia/Compiler/src/types.jl:305-317`).
- **World age** (Belyakova et al., OOPSLA 2020, the Juliette calculus) is what lets Julia inline despite `eval`.
- **[inferred]** This matters a lot for verification. A frame runs in a fixed world, so compiled code valid for that world stays valid while the frame runs, even if methods are redefined. A Julia compiler in this style needs **invalidation between entries, not deoptimization inside a frame**. CoreJIT's hardest machinery (speculation, frame reconstruction) is not required unless Verne chooses to speculate. This should be checked against binding partitions (`docs/design/world-age.md`) before anyone relies on it.

### What subset to compile first

Method bodies whose slots and SSA values can all be typed as `Int64`, `Float64` or `Bool` from the dispatch signature; builtins only; calls only where dispatch on inferred types gives one method; no globals except constant functions. This needs:

1. A result-type and effect table for builtins (#344 idea 9 already proposes it), proved against the builtin specs.
2. A forward dataflow over the CFG on a flat lattice (Bottom, the three types, Any), with a soundness lemma: every run's values have the inferred types. This is a small abstract interpretation, far less than Julia's inference, and Verne has none today.
3. Return types of callees: start with "Any unless trivially known"; recursion then needs a fixpoint, so defer it.
4. A typed register form and its refinement against `run_from`.

`collatz`, the nested loop and `fib` with `::Int` fit this subset, apart from recursion's return type.

## 3. Far-out risks, ranked

### R1. The contracts observe internals a faster engine would not reproduce

**What goes wrong.** `spec.apply` interns `Tuple{typeof(f), typeof(x)…}` and returns a process with the **grown type store** (`EvalIr.antt:207-216`). Handles then appear inside values (`Value::Type(h, shown)`). `run_program`'s result, and the lowering theorem over it, equate whole processes, store included. A cache hit that skips interning, or compiled code that never builds the call tuple, is therefore **not equal** to the spec, even though no Julia program can tell. #352's "a hit equals `dispatch`" still has to build and intern the key, keeping the linear search. Fuel has the same shape: it counts statements in each frame, so any engine that fuses or removes statements must simulate the count.

**Bites at** #352/#353 (M7), badly at M9, where parametric types instantiate at run time.
**Decision now.** State what a backend must preserve: outcome, output trace, and globals up to a relation on stores (extension or renaming), not process equality. Or make dispatch take a list of argument types without interning a tuple.
**Cost.** Now: one relation and a changed `apply`. Later: every theorem added from M8 to M11 that mentions `Process` equality, plus heap handles, which will pose the same question for allocation order (escape analysis, unboxing).
**Confidence.** High on the facts; medium-high on the cost.

### R2. Control state lives on Rattle's call stack

**What goes wrong.** `apply` to `run_callee` to `run_from` recurses natively; the caller's `Frame` sits in the caller's `Machine`, and temporaries sit in locals such as `vals` in `reads`. Consequences:

- **M8 GC.** #27 lists "interpreter frames" as roots. A collector called from a callee cannot reach the frames of its callers through the data it is given. Recursion would need a shadow stack threaded through every function, which is the explicit stack by another name.
- **M10.** Handlers need an explicit stack (#344). Also `StackOverflowError` is a depth constant tied to a 1 GiB thread (`main.rt:97`) at ~3 KB a level.
- **Later.** Tiering, on-stack replacement, tasks, and a debugger all need frames as data.

**Bites at** M8 (next major milestone).
**Decision now.** Make the frame stack a `Vec<Frame>` in `Machine` before M8. The spec may stay recursive; the code is proved equal to it (the "same contract" rule). Proving GC safety wants the stack in the spec too.
**Cost.** `eval_ir.rt` is about 1,000 lines with about 3,300 lines of eval proofs today. #740 is adding to it, M8 and M10 will add much more.
**Confidence.** High.

### R3. Values are copied trees, and the next types are being added that way

**What goes wrong.** `Value` owns its children. #744 decides strings are `Value::Str(Vec<u8>)`, "copied, not shared", so each read of a string variable copies it, and a loop over a long string becomes quadratic **[inferred]**. `Instance` deep-copies its fields on every read. When M8 introduces handles there will be two representations, and every builtin contract written over tree values has to be revisited for heap-held fields (an immutable struct holding an array).
**Bites at** M8, and in ordinary text programs from #744.
**Decision now.** Keep the spec's `Value` as it is (the right model for immutables), but hide the code representation behind the model: shared (`Rc`-like) or store-handle payloads for strings, tuples, instances and names. Whether Rattle's `Rc` proves conveniently is unverified.
**Cost.** Low now: one `Model` impl each. High after many builtins pattern-match on the owned form.
**Confidence.** Medium-high.

### R4. Names are byte strings and every table is one linear list

**What goes wrong.** IR operands are `Global(Module, Vec<u8>)`; lookup, builtin recognition and dispatch are scans. Cost grows with the size of the program, which the probes show. Loading `Base` (#103, #101) multiplies types and methods by hundreds; calls would then cost around 100 us.
**Bites at** M11 (modules, prelude) and `Base` loading.
**Decision now.** At M11, when modules arrive, resolve a global to a **binding index** at definition or lowering time, as Julia resolves `GlobalRef` to a binding **[memory]**. Give each function its own method table. Both change specs, and M11 will rewrite this area anyway.
**Cost.** Moderate if done with M11; high if M11 adds `(module, name)` string pairs everywhere first.
**Confidence.** High on the growth, medium on which design.

### R5. Fuel as built makes real programs fail, and #664 as written would make it worse

**What goes wrong.** A loop of ~100k iterations fails today. #664 proposes one budget for the whole run; with the CLI's constant at 1,000,000 that would stop **any** program after about 0.5 s of work at today's speed **[inferred]**. Conformance and fuzzing need a small budget; users need a practically unbounded one. A counted budget also forces every future engine to count (R1).
**Bites at** now; then at every benchmark (#121 cannot run meaningful sizes).
**Decision now.** Split the two: the CLI passes a huge budget (for example 2^62), tests pass small ones. Prove fuel monotonicity (#346) so theorems read "for all sufficient fuel". Charge fuel only at back-edges and calls, so that straight-line code can be compiled freely.
**Cost.** Small now.
**Confidence.** High.

### R6. The session is a pure function of the whole run

**What goes wrong.** `session` returns a list of effects after the program ends. Nothing streams, the trace grows without bound, a killed or overflowing program loses all output, and `readline` cannot be expressed: input after output needs interaction.
**Bites at** M10 (exceptions and text) and M11 (CLI); #367's trace-of-events design is the right base.
**Decision now.** Make the run resumable: it returns "emit these bytes and continue" or "need input", with the frame stack from R2 as the continuation. The same contract then reads over the concatenation of chunks.
**Cost.** Small once R2 is done; awkward without it.
**Confidence.** High on behaviour; medium on priority.

### R7. No path from Rattle to executing generated code, or to another target

**What goes wrong.** A native JIT needs writable then executable memory and an indirect jump into bytes. Rattle offers neither, and a foreign shim would give up the theorem over the executable and break the portability rule. "Verne runs wherever Rattle can compile to" is today one target.
**Bites at** the horizon stage only.
**Decision now.** Do not design around a native JIT. Keep the seam as "another evaluator of a lower form". Ask the Rattle project whether an "execute code satisfying this x86 spec" primitive or a Wasm target is planned.
**Cost.** None now; large if assumed and then unavailable.
**Confidence.** High on today's facts; no knowledge of Rattle's plans.

## Staged roadmap (each stage keeps the contracts)

| Stage | Work | Gate: the measurement that justifies it | Proof burden |
|---|---|---|---|
| 0 | `o3 = True`; fix builtin-name lookup; raise the CLI fuel; commit a benchmark set | Done: 77% of samples in `base_name`, 4x by workaround | Very small |
| 1 | No per-call cost that grows with program size: `well_formed` as an invariant, indexed globals and interning, per-function tables | The per-type and per-method probes go flat | Index invariants |
| 2 | R1 and R2: observation relation, explicit frame stack, shared payloads | M8 starts; profile shows allocation and cloning dominate | Real work; no spec behaviour change |
| 3 | Resolved ("linked") IR and a tight evaluator; call-site and leaf caches (#352, #353) | Dispatch and name resolution still above ~25% of samples after stages 0-1 | New form, simulation proof |
| 4 | Type inference for the scalar subset; per-signature specialized, unboxed register code, run by a second proved evaluator | Tag checks and boxing dominate on the scalar kernels | Inference soundness; refinement. Research-sized |
| 5 | Machine code or Wasm | Stage 4 measured and insufficient, **and** Rattle can execute or target it | SafeJIT and FM-JIT scale |

Stages 4 and 5 can also be **ahead of time**: emit specialized code and compile it with Rattle's verified backend, with the interpreter linked in for `eval` and uncovered methods **[inferred]**. That avoids executable memory, but needs a proof that the emitted program refines the interpreter, or per-program checking.

What the interpreter should keep open now: frames and handlers as data; contracts that observe behaviour, not handles or statement counts; a single `invoke` point for calls (#353); method tables with world intervals (already there); IR that stays `CodeInfo`-shaped with derived forms produced from it, never replacing it; value representation hidden behind `Model`.

## 4. Proposal drafts

### P1. Make the interpreter's state data before M8: frame stack, handler slot, resumable run

**Problem.** Control state is on Rattle's stack. GC roots, handlers, streaming output and any second engine need it as data (R2, R6).

**Proposal.** `Machine` holds `Vec<Frame>` (body index, pc, slots, SSA values, world, a handler list left empty). `run_from` becomes one loop that pushes on call and pops on return. `spec.EvalIr` stays; the loop is proved equal to it with an invariant relating the stack to the pending recursive calls. When M8 begins, decide whether the stack-machine form becomes the spec, because the GC's claim quantifies over roots. The run can then return between chunks of output.

**Alternatives.** (a) Keep recursion and pass a shadow root list: smaller now, two structures to keep consistent, no help for resumption. (b) Conservative stack scanning: not expressible in Rattle. (c) Reference counting instead of tracing: avoids roots but leaks cycles and contradicts SPEC's mark-and-sweep claim.

**Cost now.** One to a few sessions of proof work **[inferred]**; the refinement invariant over a stack is the hard part.

**Saves later.** Rewriting the eval proofs after M8 and M10 have multiplied them; the 1 GiB-thread workaround; a prerequisite for tiering.

**First step (spike, one session).** In a scratch branch, cover only `Stmt::Call` to a user function, `Ret`, `Goto`, `GotoIfNot` and builtins: write the loop, state equality with `run_from_with`, and see whether the invariant proves. Measure proof lines, `fib` speed, and the maximum depth.

**Open questions.** Should the recursive spec remain the definition of Verne's semantics, with the machine only an implementation? Do tasks ever come into scope?

### P2. A backend contract: what any cache or compiled engine must preserve

**Problem.** Theorems equate whole `Process` values including type-store handles, and fuel counts statements (R1, R5).

**Proposal.** (1) Define `agrees p q`: equal traces and ending, and globals and definitions equal up to a store embedding that maps handles in values. (2) State #353's obligation as "for all fuel at which `eval_ir` finishes, the backend finishes with an agreeing result". (3) Charge fuel at back-edges and calls only, with the monotonicity lemma of #346. (4) Separate the CLI budget from test budgets. (5) Alternatively to (1) for dispatch: define `dispatch` on a list of argument types so that a call allocates nothing in the store.

**Alternatives.** Keep exact equality and make every engine intern identically (cheap proofs today; forbids the main speedups). Make the store canonical and pre-interned (impossible once parametric types appear at run time).

**Cost now.** A spec, a changed `apply`, and lemma updates in `lower`.

**Saves later.** Avoids restating every theorem between M8 and M12 when the first cache or unboxed path arrives. It applies to heap allocation order too.

**First step.** Change only `spec.apply` to drop the interned tuple from the resulting store (or dispatch on the list), and count which proofs break. That number is the answer to "how expensive is this already?".

**Open questions.** Is a relation on processes acceptable in the reader's trusted base, or should handles be removed from observable state altogether? Should fuel remain in user-visible behaviour at all?

### P3. Performance stage 0 and 1: a benchmark set, then the cheap factor of several

**Problem.** Verne is ~10-20x behind Julia's non-compiling mode, mostly from avoidable work; nothing tracks it.

**Proposal.** A `tests/bench/` set (the four kernels here, plus program-size probes) with a script that runs Verne, Julia and `--compile=min`; then, in order: `o3 = True`; builtin recognition before type names, without building `Decl`s; `op_of` once; CLI fuel raised; `well_formed` carried as an invariant; per-function method tables.

**Alternatives.** Wait for #125's Rattle bench library (a shell script is enough to start #121). Jump to a resolved IR (larger, and premature while a 4x sits in a lookup order).

**Cost now.** A day-scale set of small PRs **[inferred]**.

**Saves later.** Usable conformance and fuzzing speeds; honest profiles for every later decision; a regression alarm when M8 lands.

**First step (spike, under one session).** Build twice, with and without `o3 = True`, and with `base_name` reordered in an unproved target; run the four kernels. This measures the two factors, neither of which I could measure without building. Also confirm what level a proved binary is compiled at today: `bazel/rules.bzl` passes `-O3` to a binary's verdict only when `o3` is set, while its libraries ship O3 objects, so which code ends up in `verne` should be checked from the build actions.

**Open questions.** Is there a target ("within 3x of `julia --compile=min`" seems a reasonable first one)? Is a longer proof time for the `o3` binary acceptable in presubmit?

## Not verified

- Effect of `o3 = True`: not built. That `verne` is at dev level is read from `rules.bzl` and the BUILD file, not from the build log.
- Profile shares come from 94 gdb samples of one program.
- Statement rates rest on Julia's lowering, not a count in Verne.
- That strings and instances cause quadratic behaviour (R3) is inferred from the representation; strings do not exist yet.
- That no verified Futamura-style compiler exists: a few searches only.
- SafeJIT: abstract page only. Myreen, copy-and-patch, CakeML, Jitk, Truffle and RPython: memory.
- Julia's per-call figures may still include optimizations (unrolling, closed forms); treat the thousands-fold ratios as orders of magnitude. I dropped the dispatch kernel from that comparison because Julia evidently folded it away.

## 5. Sources

**Code and issues**
- `crates/verne/eval/src/{eval_ir,eval,reflect,builtins,process}.rt`; `eval/specs/EvalIr.antt`
- `crates/verne/types/src/{lib,type_of,fast,subtype}.rt`; `crates/verne/dispatch/src/lib.rt`
- `crates/verne/cli/src/{lib,session}.rt`; `cli/specs/Lib.antt`; `cli/verne/BUILD.bazel`, `cli/verne/src/main.rt`
- `docs/SPEC.md`, `docs/TOOLCHAIN.md`, `docs/design/world-age.md`
- Issues #27, #101, #121, #122, #125, #243, #344, #352, #353, #644, #664, #744
- `rattle/rattle/docs/{GUIDE,REFERENCE}.md`, `rattle/rattle/bazel/rules.bzl`, `rattle/rattle/compiler/backend/README.md`, `rattle/x86-model/`
- `julia/Compiler/src/types.jl:305-317`

**Literature**
- Myreen, Verified JIT compiler on x86, POPL 2010: https://www.cl.cam.ac.uk/~mom22/jit/jit.pdf
- Flückiger et al., POPL 2018: https://arxiv.org/abs/1711.03050
- Barrière et al., CoreJIT, POPL 2021: https://aurele-barriere.github.io/papers/corejit.pdf
- Barrière, Blazy, Pichardie, POPL 2023: https://arxiv.org/abs/2212.03129
- Ebner, SafeJIT, 2026: https://arxiv.org/abs/2611.28436
- Fallin, Bernstein, weval, PLDI 2025: https://arxiv.org/abs/2411.10559
- CertiCoq-Wasm, CPP 2025: https://www.cl.cam.ac.uk/~jp622/certicoq-wasm.pdf
- Pelenitsyn et al., Type stability in Julia, OOPSLA 2021: https://arxiv.org/abs/2109.01950
- Belyakova et al., World age in Julia, OOPSLA 2020: https://arxiv.org/abs/2010.07516
- Xu, Kjolstad, Copy-and-patch, OOPSLA 2021: https://doi.org/10.1145/3485513 [memory]

**Scratch programs and scripts:** [probes/perf/](probes/perf/)
