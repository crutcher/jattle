# RFC 02: The machine: frames, roots, handlers and effects as data, before M8

> **Follow-up verdict: adopt.** 2026-12-24, Opus follow-up of items 1–4, started from `4b500b9` and rebased
> onto `1bde1a2` after #864; branch `rfc/02`. Items 5 and 6 are open.
>
> - **`eval_ir_in` runs on the proved stack machine, and the recursion is gone** (`cca07a3`). Callers wait
>   as data in a `State` beside `Machine`, a `Dest` says where a callee's value goes, one fuel budget
>   covers the run, and the room is 100,000 callers, tested as room left. `runner`, `depth`,
>   `run_callee`, the seven recursion measures, `runner-pos` and `callee-runs` are deleted (716 lines of
>   `crates/` out, 216 in). `eval`, `lower` and `cli` prove; `lower-refines` is unchanged, through
>   `s_eval_ir-flat`. Twelve planted bugs are refused.
> - **Same output.** All 107 conformance programs give the same stdout, stderr and exit status from the
>   recursive and the stack builds, and `run_check` passes on the machine.
> - **No slower, and under a third of the memory** (proved O3 builds, load about 100): `fib(25)` in 1.16 s
>   against 1.17 s; depth 99,990 in 0.63 s of CPU against 0.77 s, and 84 MB against 288 MB, 0.82 KB a
>   waiting caller. On an 8 MB thread the stack build reaches the room; the recursion stops at 4,329.
> - **The CLI's budget is 2^62 moves a statement**, calls included, quick fix 05's number. A runaway loop
>   runs until it is killed, as in Julia, but prints nothing before, until the trace streams (item 5).
> - **Eval's reproof of a one-line edit takes 73 s**, past AGENTS.md's 30 s. Eval was already 40% past
>   the line budget on `main`; the machine adds 2.3%. Where it would split is in Experiment.

> **Verdict: revise.** 2026-12-23, Opus review of `7f00e9a`; code half and `main`'s mutable-struct heap (#740, to
> `941d256`) added the same day.
> Brief: [../reviews/02-the-machine.md](../reviews/02-the-machine.md).
>
> - **The direction is right, and cheaper for the proofs than the draft feared.** `Refine.antt` never runs
>   a method body: `eval_ir` runs with no bodies, so every run lowering's theorem covers is builtin-only.
>   With the running activation kept as today's `Machine`, the stack machine's run with no bodies is
>   today's `run_from`, as a lemma (`s_run-flat`, checked in the review's spike). Restating lowering's
>   theorem over the machine then changed 5 lines of `Refine.antt` and 2 of `Front.antt`, and it checks.
> - **And the code is no slower.** An unproved stack loop in `eval_ir_in` (240 lines) gives the same output
>   on all 76 conformance programs. It runs `fib(25)` at the same speed, and depth 99,990 in two thirds of
>   the time and a third of the memory. On an 8 MB thread it held ten million callers; the recursion
>   stops at depth 4,806 there. The heap that has landed on `main` (#740's mutable structs, not M8)
>   touched no call path and contradicts nothing here.
> - **The draft's shape loses the proof saving.** `Machine = { task : Task, process }` with a `List Activation` puts
>   the frame behind a list head with no guaranteed top. `Refine.antt` names `Machine.frame` on 125 lines
>   and `put_value`, `put_slot` or `with_process` on 61 more, through records that compute today. Keep
>   `Machine` as the running activation, and put the callers in a `State` beside it (heap R1, proofeng
>   R3a proposed this; the draft took control P1's shape).
> - **Two things are missing.** The caller's continuation must say where the value goes, a statement's
>   value or an assignment's target (1.14 lowers `x = f(y)` to `_7 = (%7)(_2)`, and a store to a global can
>   throw after the return), not `result_stmt`. And the stack-generic lemma that a proof of calls needs:
>   it holds only with the depth limit stated as room left, `move (lim + length k) (above k s) ≡ lifted k
>   (move lim s)` (`move-above`, checked; a planted absolute test is refused), not as `length stack = depth`.
> - **Writes should stay trace events.** `Agree` and `Refines` compare whole processes, trace included.
>   Making writes requests would change lowering's theorem. Stream the trace from a resumable run, and
>   make only reads requests. A proved toy machine and its partial driver show that this streams.
> - **Several facts were off:** total work through calls is bounded (exponentially in fuel), not
>   unbounded; running out of fuel keeps earlier output, and only a host abort loses it; AnTT has
>   coinductive types as M-types in its library; and Julia's own interpreter recurses natively for calls
>   and `try`. "Before M8" still holds, since M8 (#27) hasn't started. Name the trigger exactly, though:
>   whichever of M8's roots, #664's fix or M10's handlers is built on `runner` first.

*Scratch draft, 2026-12-23, against `main` at `7f00e9a`; revised by review the same day. Not a decision.
Paths without a prefix are under `crates/verne/`; line numbers are at `7f00e9a`. Research behind it, in
`docs/frontier/research/`: heap (R1, P2), control (R3–R7, P1, P3), foreign (R1, RFC A), perf (R2, R6,
P1), proofeng (R3, R5, P2). Five of the nine streams reached this independently. The review's spike is
`eval/lemmas/Machine.antt`, a restated `Refines` and an unproved stack loop in `eval_ir.rt`, in the three
`spike:` commits on `review/rfc-02`, and the IO half's toy machine in a fourth;
see Experiment.*

## Context

Verne is Julia 1.14's core, written in Rattle (a verified language) with specs and proofs in AnTT. A
program is lowered to IR and run by `eval_ir`, whose spec is `eval/specs/EvalIr.antt` and whose code is
`eval/src/eval_ir.rt`. A `Machine` holds one frame (slots and SSA values), the `Process` (globals,
definitions with the type store, method bodies, the output trace, and on `main` a heap) and the world
age. `step` runs one statement; `run_from` loops over statements. Lowering's theorem `lower-refines`
(`lower/proofs/Refine.antt:5038`) ties `eval_ir` to `reval`, the resolved-tree evaluator.

Milestones involved (`docs/SPEC.md:244-256`): **M7** functions and dispatch (landing now, #740), **M8**
heap and arrays (the collector, `Vector`, `String`), **M10** exceptions and text (`try`/`catch`, stack
traces, `show`), **M11** modules and the CLI (a REPL), **M12** metaprogramming (macros that run during
lowering).

## Problem

`eval_ir` keeps the caller's state on Rattle's native stack. A user call runs the callee in a fresh
`Machine` one level down, through `runner`, recursively, on a 1 GiB thread, up to 100,000 calls deep.
This was a deliberate choice of #654's layer 4c-3 ("the recursion kept structural for AnTT"), made after
#336 had built the frame and `step`. Several things on the roadmap need the callers' state as data, and
each will otherwise thread through the recursion separately:

| Need | Why the native stack fails it |
|---|---|
| **GC roots (M8, #27)** | `run_callee` builds a new `Machine`, swaps only the process in, and recurses. The caller's frame and the evaluated callee and arguments sit in Rust locals; in the spec they sit in the pending `returned_from (r body …) m2`. No collector given today's `Machine` can see them. #27 lists "interpreter frames" as roots. Recursion can still be made to work with a root chain passed down (Julia's own `gcstack` is one), at the price of a parameter and a frame lemma on every evaluator function. |
| **Handlers (M10)** | `try` across calls must unwind frames. With recursion, every level returns `thrown` and the caller's step re-raises it. Julia's interpreter does this with `jl_setjmp` and a nested `eval_body` per `enter`, which Rattle doesn't have. |
| **Fuel through calls (#664)** | A callee starts with the caller's remaining fuel and doesn't hand back what it spent, so total work is bounded only exponentially in the fuel: a loop of 200 calls, each running 50,000 iterations, ran about 5×10⁷ statements under one statement's 10⁶ budget (72.6 s). With one `run` loop, one budget is true by construction. |
| **Interactive input, streaming output, a REPL (M10, M11)** | The CLI's `session` returns all output after the run, under a total evaluator that can't read. Nothing appears until the program ends, `readline` has no answer, and a host abort (a kill, a host stack overflow, memory) loses all output; running out of fuel does not. A total evaluator can pause mid-call only if the whole continuation is data. |
| **Stack traces (M10)** | A trace is a `map` over the stack, captured at `throw`. |
| **Tasks (a non-goal, but)** | Base's `print` takes the stream's lock, and on 1.14 a `println` to a pipe or pty lets another task run. With frames as data, a task is a saved stack and `yieldto` swaps two of them. |
| **A second engine (#353), portability (#101)** | Tiering, caches and compiled code need frames to enter and leave. A 1 GiB thread may not be available on wasm or embedded targets (not checked). |

Each of the first two alone has a recursive answer (a root chain; a `thrown` result per level, as Julia's
interpreter does). What only an explicit stack gives is all of them at once: roots as a plain function of
the state, one budget, and a run that can stop and resume.

#344's spike recommended exactly this (§5.6, "a stack of frames inside the machine state, not Rattle
recursion"). #336 adopted the frame and `step`, and left the handler stack for M10; #654 then added calls
by recursion.

## Evidence

- **Calls recurse in the spec.** `runner` (`eval/specs/EvalIr.antt:499-501`) runs a method body
  `run_from_with (runner bs k) …` one level down, and returns `thrown stack_overflow` at depth zero.
  `depth = 100000` (`EvalIr.antt:493-494`), "which a 1 GiB stack (the binary's session thread) allows
  with margin, at about 3 KB a level". *Rechecked.*
- **And in the code.** `run_callee` (`eval/src/eval_ir.rt:602-627`) builds
  `Machine { frame: …, process: empty_process(), world: m.world }`, swaps the process in, calls
  `run_from(body, fuel, 1, &mut callee, depth - 1, bodies)` and swaps it back. The caller's frame stays
  in the caller's Rust locals. Totality rests on seven mutual-recursion measures `8 * d + k`
  (`eval/proofs/Invariants.antt:243-262`). *Rechecked.*
- **The 1 GiB thread.** `cli/src/lib.rt:344` (`interpret_deep`) and `cli/verne/src/main.rt:97` run the
  session under `thread::join_with_stack(1 << 30, …)`. The binary's comment gives a second reason: the
  front end recurses along a node's arguments (#310). A recursion 99,990 deep peaks at 319 MB.
  *Rechecked.*
- **Fuel.** `run_from` passes each step `f - 1` (`eval_ir.rt:929`), and `run_callee` runs the body with
  that budget; the caller's count doesn't go down by what the callee used. The CLI gives each top-level
  statement `FUEL = 1000000` (`cli/src/lib.rt:35`). A 100,000-iteration loop in one function runs out of
  fuel; 50,000 doesn't. A recursion 100,001 deep runs out of fuel before it reaches the depth limit.
  *Rechecked* (`verne` built from `main` on 2026-12-23).
- **Output is collected, then emitted.** `ran` (`cli/src/session.rt:41-54`) runs the program into a
  buffer and pushes `Effect::Write(1, printed)`, then `Effect::Write(2, err)`, then `Effect::Exit`. With
  `2>&1` on a pipe, Julia prints `1`, a soft-scope warning, `2`; `verne` prints `1`, `2`, the warning
  (`docs/frontier/quick-fixes/11-stream-interleaving.md`). That warning comes from lowering, between
  top-level statements, so this one needs no machine: the trace already has the order. *Rechecked.*
- **Size of what changes now.** `EvalIr.antt` is 547 lines, `eval_ir.rt` 1,022, `eval/proofs/Calls.antt`
  196, `eval/lemmas/Walk.antt` 75 (537, 981, 196 and 75 on `main` at `775fd7e`). *Rechecked.*
- **What `Refine.antt` depends on.** It imports `Machine`, `Frame`, `step`, `put_value`, `put_slot`,
  `with_process` and `walk`, and nothing about calls into bodies: `runner`, `apply`, `run_callee` and
  `call_entry` appear nowhere in it. `Machine.frame` is on 125 of its lines, and 186 name it or
  `put_value`, `put_slot` or `with_process`. *Measured.*
- **Throw conclusions in the refinement proof.** `Sim … (rv.threw y)` (`lower/proofs/Refine.antt:149`)
  says the walk *ends* with `thrown y`; `Refine.antt` (5,078 lines; 5,175 on `main`) has 22 explicit
  `ended (finished (thrown …` conclusions. *Rechecked.*
- **The refinement doesn't cover calls yet.** `Supp` is `⊥` for all five definition forms
  (`Refine.antt:4711-4716`), and `eval_ir` runs with no bodies (`run_from` is `runner none`), so user calls
  aren't in `lower-refines`; builtin calls are (`invoke-sim`, `call-walks`, `Refine.antt:736-790`).
  Calls can enter it only once `reval` has methods (RFC 04). *Rechecked.*
- **Julia.** `print(io::IO, x)` takes `lock(io)` (`base/strings/io.jl:32-39` at `v1.14.0-rc1`). Julia's
  interpreter catches with `jl_setjmp` and runs the protected code in a nested `eval_body`
  (`src/interpreter.c:701-711`); calls also recurse (`eval_body` at 978, 1037, 1060). On 1.14.0-rc1 a
  `println` lets a scheduled task run when stdout is a pipe or a pty, and not when it is a file (control
  probe `y.jl`, rerun). *Rechecked.*
- **Julia 1.14's handler IR.** `Core.EnterNode(catch, scope)`, `Expr(:leave, %3, %1)` naming the enter
  statements to leave, `Expr(:pop_exception, %3)` naming one, and `Expr(:the_exception)` (`code_lowered`
  on 1.14.0-rc1). *Rechecked.*

## Proposal

```
Frame, Machine = { frame, process, world }    -- unchanged: the running activation (M10 adds handlers)
Dest      = to_ssa i | to_place t              -- where a callee's value goes in its caller
Suspended = { code, pc, frame, world, dest }   -- a caller waiting (M10: + its handlers)
State     = { code, pc, m : Machine, callers : List Suspended }    -- M10: + the exception stack
SControl  = plain Control | s_call body entry dest
s_step    : bodies → CodeInfo → ℕ → Stmt → MS Machine SControl     -- frame-local by its type
move      : room → bodies → State → going State | stopped Result Machine
s_run     : fuel → room → bodies → State → Result × Machine        -- one budget
```

1. **The stack is in the spec,** not only in the code. A code loop over an explicit stack can be proved
   against a recursive spec only through an invariant that describes the spec's pending calls as data,
   which is the spec stack by another name (perf R2). A recursive spec with a root chain passed down is
   possible for GC alone, but adds a parameter and a frame lemma to every evaluator function and gives
   no resumption. With the stack in the spec, roots are a plain function of the `State`.
2. **The running activation stays today's `Machine`.** The callers sit beside it in `State`, so `step`,
   `walk` and every lemma stated over `Machine` keep their meaning. `s_step` is frame-local by its type:
   a call into a body returns `s_call` with the callee's entry machine, and only `move` pushes and pops.
   With no bodies, `s_step` is today's `step` and `s_run` is today's `run_from`, as checked lemmas.
3. **The caller says where the value goes** (`Dest`): statement `i`'s value, or an assignment's target.
   A store to a global after the return can throw, as a step of the caller.
4. **Throw:** take the innermost handler of the running activation; if there is none, pop and repeat.
   Pops cost no fuel. An abort (RFC 01) skips handlers.
5. **`StackOverflowError` when the room is used up.** State the limit as room left above the stack, and
   test `length callers < lim` at a call. A run above a stack `k` is then the same run with
   `lim + length k`, which is the lemma a proof of calls needs (Experiment).
6. **One fuel budget per run (#664),** charged per move, or only at back-edges and calls so later engines
   can compile straight-line code freely (RFC 10). The CLI passes a practically unbounded budget; tests
   pass small ones.
7. **A run can stop and resume; reads are requests.** Writes stay events in the process's trace, which
   `Agree` and `Refines` compare; the run returns its `State` after an event or after a number of moves,
   and the binary writes the trace's new part. A read leaves the machine as `Blocked(read, State)`, and
   `resume(State, reply)` continues. A run's meaning is a function of the program and its replies. The
   binary is a small partial loop over total `s_run`, as Rattle's `tests/programs/cat` is over its
   reads. #313's planned log invariant (a prefix of the claimed output) fits. stderr still needs #556 for
   `Kept`, or `cat`'s `Own` framework.
8. **Rules that keep it open:**
   - **Builtins are leaves.** A Rattle builtin never calls back into Julia (no native recursion into
     `show`, `==`, `iterate` or `convert`). A callback is prelude Julia or an `s_call`. `run_builtin` is
     the single seam today (#740). Builtins that must call Julia mid-way (`Core._apply_iterate` over a
     non-tuple, `invokelatest`, `Core.kwcall` into a body) are prelude Julia, or get a continuation kind
     on the stack: decide which before the first one lands.
   - **Live values have a home.** At any point that can re-enter `s_run`, every live `Value` is in a slot,
     an SSA value, a suspended caller or the exception stack. Collect only at the head of `s_run`'s loop
     (RFC 03).
   - **Events carry bytes.** `uncaught` carries an `Exception` holding `Value`s that the CLI renders
     after the run. On `main` a value can now be a `ref` to a heap cell (#820), so a REPL or a logged
     `catch` would report mutated contents. Render when the event is emitted.
   - **Nested runs share the stack.** `eval` or `include` called from a function, and macro expansion
     during lowering (M12), run Julia code while a run is suspended. Make them requests that push onto the
     same `State`, or the roots must cover every suspended `State`.
   - **Per-task state lives together**: callers, handlers, the exception stack, world age, and later
     `ScopedValue` scope and the RNG, in `State`. Tasks are then a list of `State`s.
9. **Name the throw conclusion in `Refine.antt`** (`Unwinds`, "ends with `y`") and route its propagation
   through one lemma. It is cheap insurance, not a saving of M10's work: with handlers in the running
   activation, `walk` consults them, `NodeSim` gains the handler context, and each of the 22 places a
   throw originates is re-proved through the handler lookup.

## Alternatives

- **Keep recursion; return `thrown` through `runner` and handle `try` per frame.** The smallest change
  for M10 exceptions, and what Julia's interpreter does. It gives no roots without a root chain, no
  traces without a shadow stack, no resumption and no tasks, and depth stays tied to the host.
- **Recursion with a root chain passed down, plus a frame lemma** ("a run never changes objects reachable
  only from the chain"). Julia's `gcstack` is this design. A smaller diff with a subtler invariant on
  every evaluator function, and it doesn't help resumption.
- **The stack only in the code, the spec recursive** (the perf report's P1), proved equal by an invariant
  relating the stack to pending recursive calls. That invariant needs the spec's pending calls as data,
  so it costs what the spec stack costs, and GC and handler claims would still be stated against
  recursion.
- **The draft's shape, `Machine = { task : Task, process }`.** The same machine, with the frame behind
  the head of a list. Every lemma over `Machine.frame` then needs a non-empty stack, or a default frame,
  and stops computing through `put_value`. Rejected for item 2's shape, which keeps the per-task record
  as `State`.
- **A full CEK machine over `Expr`.** Rejected: IR is already the form Julia and a future JIT use.
- **Interaction trees or effect handlers in the spec.** AnTT has no coinduction in its kernel; it offers
  M-types in its library (`std.M`). That is heavy machinery for little gain over requests and resume.

## Experiment

**Run by the review** (spike on `review/rfc-02`: `eval/lemmas/Machine.antt`, beside today's spec,
changing nothing in it, then `Refines` restated over it; a third commit runs the code half, a fourth
the IO half). It states the proposal's machine in the spec, with calls and returns and no
handlers, and checks:

- `s_step-none`: with no bodies, `s_step` is today's `step` (frame-locality, as a lemma);
- `s_run-flat`: with no bodies and no callers, `s_run` is today's `run_from`, at any fuel and room;
- `move-above` and `s_walk-above`: a move, and a walk still running, above any stack `k` is the same with
  `length k` more room (the stack-generic lemma).

**Measured.**

- **It checks.** `bazel build //crates/verne/eval` passes with the spike: 366 lines, about 190 of
  definitions (the frame-local step is mostly a copy of `apply` that doesn't run the body) and 12
  lemmas, closed by `grind` with the case splits written out.
- **Lowering's theorem, restated over the machine.** A second `spike:` commit defines `s_eval_ir`, the
  machine's run with no bodies, proves `s_eval_ir-flat` (it equals `eval_ir`), and restates `Refines`
  over it. That changed 5 lines of `Refine.antt` (an import, `Refines`' three clauses, `ended-runs`,
  which now bridges by `s_eval_ir-flat`) and 2 of `Front.antt` (`runs-of`). `lower-refines` and every
  other lemma checked unchanged, and `bazel build //crates/verne/lower` passes. `Walk.antt` needed
  nothing; `Calls.antt` is rewritten only with the code.
- **Planted bugs:** six in the spike and three in the restated theorem, all refused. One plant states
  the depth test as the draft does, absolutely (`length callers < depth`): `moved-above` then fails,
  with the checker's counterexample `length cs = 0`, `length (cs ++ k) = 100000` (above a full stack,
  the short run calls and the long one overflows).
- **Check time:** the spike builds in 21–64 s and `lower` with the restated theorem in 45 s, with AnTT's
  proof cache warm. The cache is shared with other sessions, so no cold time was taken, and a cold
  `Refine.antt` check, before or after, was not measured.
- **Effort:** two builds for the spike (one error: `lifted` had to spell out its patterns), one for the
  restatement.

**What it shows.** The draft's forecast ("most builtin-only lemmas survive") is beaten for item 2's
shape: all of them survive, through one bridge lemma. It doesn't show the code, calls inside lowering's
theorem (which wait for `reval`'s methods), or handlers. The draft's own shape was not run; its cost
would fall on the 186 lines of `Refine.antt` that name `Machine.frame`, `put_value`, `put_slot` or
`with_process`, each of which would see a list head in place of a frame.

**The code half, measured** (third `spike:` commit; follow-up the same day). `eval_ir_in` runs on a loop
over a `Vec<Suspended>` in item 2's shape: `s_step` returns `Enter(body, frame, dest)` for a call into a
body, and `s_run` pushes, pops, delivers through `Dest`, keeps one fuel budget, and throws
`StackOverflowError` when `S_DEPTH` callers wait. It adds 240 lines to `eval_ir.rt`, all copies of
`call`/`user_call`/`apply` with the body not run, plus the loop. It is unproved and has no contracts.
Two unproved O3 binaries (`docs/frontier/reviews/02/verne_big`, 1 GiB session thread; `verne_small`,
8 MB) were built from the tree before and after, so both sides of each comparison are built the same way.
Raw runs are in `docs/frontier/reviews/02/timing/results.txt`, pinned to one core, with a load average of
8–20 on 32 cores.

- **Same behaviour.** All 76 programs of `tests/conformance/run` and `unsupported` give the same output and
  exit status from the recursive build and the stack build on 8 MB. So do a few written by hand: a global
  stored after a return, an assignment to a constant after one (an error raised in the caller, through
  `Dest`), a throw in a callee, and a `MethodError`.
- **`fib(25)`: no change.** Seven runs each, median (minimum): recursive 0.58 s (0.54), stack on 1 GiB 0.60 s
  (0.55), stack on 8 MB 0.63 s (0.53). The spread is the machine's load. (The earlier 1.42 s was the
  proved `verne` from `main`, a different build.)
- **Depth 99,990: faster and smaller.** Five runs each: recursive 0.37–0.43 s and 270 MB; stack 0.26–0.34 s
  and 83 MB, the same on either thread. That is about 2.7 KB per level today and 0.8 KB per waiting caller.
- **Without the 1 GiB thread.** The recursive build on 8 MB stops at depth 4,806 (bisected); depth 4,807
  exits 133, "ran out of room". The stack build on 8 MB, with `S_DEPTH` raised to 10,000,000, runs depth
  1,000,000 in 2.6–3.9 s and 810 MB. At depth 10,000,000 it holds ten million callers in 8.07 GB and
  throws `StackOverflowError` at the limit as stated, after 38–43 s.
- **One budget changes the CLI's fuel.** Today each frame restarts from its caller's count. Under one
  budget, `FUEL = 10^6` per top-level statement would stop `fib(25)`, which runs a few million statements
  (estimated, not counted), so the spike raises it to 10^10. A runaway loop then runs for hours, not under
  a second: the CLI needs a budget it can explain, or a time limit (Open questions). The follow-up chose
  2^62 (Chosen in the follow-up).

**The code's proofs, measured by the follow-up** (the review's forecast). The seven recursion measures and
`runner-pos`/`callee-runs` went, and `run_callee` became a push. One loop invariant over `State`, stated by
`s_run`, replaced `run_from`'s (`eval/proofs/Invariants.antt:417-421`). `EvalIr.antt` gained the machine
(199 lines, item 2) and lost the recursion (79 lines in, 154 out, item 3), and `Calls.antt` went from 196
lines to 38. The copies' contracts are their spec definitions, as forecast. See "The follow-up,
measured", below.

**The IO half, measured in part** (fourth `spike:` commit, `docs/frontier/reviews/02/io`). This is a toy
machine, not Verne's. A write is an event in its trace, and a read stops it (`blocked`), the only
request. Its `step`, `run` (a fuel loop) and `resume` are `#![total]` Rattle, proved equal to their
spec. Two spec lemmas make streaming sound: `go-split` (running in chunks is running at once) and
`go-grows` (a run only adds to the trace). So a driver may stop after any number of moves and write only
the trace's new part, in order. `feed` states the whole run as a function of the program and its
replies. The driver is an unproved partial loop, three moves a chunk. With the reply a second late, it
writes the prompt 5 ms after the start, and the rest after the reply. Six planted bugs are refused
(`plants-io.json`).

**Not run.** The driver's IO contract. Rattle's `cat` proves one such contract with its `Own`/`Copying`
framework, here "the log's writes are the trace's events in order, and its reads the replies". Moving
the lemmas from the toy to Verne's machine also needs `go-grows` for every builtin: each process update
appends to the trace or keeps it.

**The follow-up, measured** (`rfc/02`, items 1–4, on `1bde1a2`). The raw runs are in
`docs/frontier/reviews/02/timing/results-proved.txt`.

- **#864 landed during the follow-up.** It moved the evaluators onto the facts library's state monad:
  `Step` is facts' (`fail` is `stop`), the process is a lens part of the machine (`machine_process`,
  `zoom`), `run_from` splits a step with `bind_split step_result`, and every builtin runs through
  `run_builtin_at` (`eval/specs/Reflect.antt:309-315`), which writes the trace with `tell_at
  process_trace` (`eval/specs/Process.antt:165-188`). The branch was rebased with no conflict. The
  machine needed 18 renames from `fail` to `stop`, the code's two models (`st.done`, `st.stop`), and
  `bind-at` restated through `bind_step` (`9ad372b`). `apply` changed only by that rename, so the
  machine's copies still follow it line for line. Item 3 states `run_from` directly, in #864's style, and
  the machine's `ready_m` and `plain_m` use facts' `map_step`.
- **Proved.** Item 1 (`2cd0792`): the spike, 366 lines of `eval/lemmas/Machine.antt`, and `Refines`
  restated (6 lines of `Refine.antt`, 3 of `Front.antt`). Item 2 (`33601eb`, `9ad372b`): the machine's
  definitions move into `eval/specs/EvalIr.antt` (`Called`, `Dest`, `Suspended`, `State`, `move` and
  `s_run`, at `:459-654`), and their copies into `eval/src/eval_ir.rt` (372 lines), each with its spec
  definition as its contract. `move_one` (`:982`) is one move, and `s_run` (`:1046`) loops over it with
  one invariant and the fuel as its measure. Item 3 (`cca07a3`): `eval_ir_in`, `run_program` and the
  code's `eval_ir` run `s_run`. The last keeps its contract, `spec.eval_ir`, through `s_eval_ir-flat`
  (`eval/proofs/EvalIr.antt:31`). `eval`, `lower` and `cli` build, and their tests pass.
- **Twelve planted bugs, all refused** (`docs/frontier/reviews/02/plants-machine.json`):
  - Three ran before the rebase, each through a full `bazel build //crates/verne/eval`, judged by its exit
    code: the entry frame without the function, the wrong body, and the bodies flipped.
  - Nine ran after it through eval's trial check (`eval.dev`). Each was judged by the goal it names
    (`caught_if`), not by the exit code:
    - a keyword call taken for a plain one (`s_call`);
    - an atom unsupported (`s_rhs`);
    - an assignment's value sent to its statement (`s_step`);
    - a statement's value put in a slot (`deliver`);
    - the absolute depth test in the code, a pop that keeps the callee's world, and a caller resumed at
      its call, not after it (all three `move_one`);
    - a pop that costs fuel (`s_run`);
    - the absolute depth test in the spec, refused by the stack-generic lemma `moved-above`
      (`eval/lemmas/Machine.antt:172-194`).
- **Same behaviour.** All 107 programs of `tests/conformance/run` and `unsupported` give the same
  stdout, stderr and exit status from the recursive build and from both stack builds. `run_check`
  compares `cli`'s run with Julia's `.out` and with the `.refused` texts, and it passes on the machine.
- **Speed and memory.** Proved O3 builds of the same tree before and after item 3 (the base is `9ad372b`
  with item 3's budget), pinned to one core, with a load average of 100–115 on 32 cores. Medians:

  | | recursion | stack, 1 GiB | stack, 8 MB |
  |---|---|---|---|
  | `fib(25)`, wall, 7 runs | 1.17 s | 1.16 s | 1.18 s |
  | depth 99,990, CPU, 5 runs | 0.77 s | 0.63 s | 0.62 s |
  | depth 99,990, peak memory | 288 MB | 84 MB | 84 MB |
  | quick fix 05's loop at 10^7, wall, 3 runs | 45.3 s | 44.5 s | – |

  That is 2.9 KB a level for the recursion, and 0.82 KB a waiting caller, as the review found. Both sides
  of `fib(25)` take twice the review's 0.58 s, mostly from the load. The build mode adds a little: the
  proved base is about 10% slower than the unproved one from the same tree (1.14 s against 1.03 s, five
  runs each). Rattle compiles a proved binary whole, and links an unproved one crate by crate.
- **The room.** Depth 99,999 runs, and depth 100,000 throws `StackOverflowError`, in all three builds. On
  an 8 MB thread the recursion stops at depth 4,329, bisected, for the proved and the unproved build
  alike. The review found 4,806 at `7f00e9a`, so the frames have grown on `main`. The stack build
  reaches the room.
- **A runaway loop.** `println(1); while true end` runs until it is killed under the 2^62 budget, in both
  builds. Killed at 60 s, it has printed nothing, since the trace is written at the end. `main`'s 10^6
  printed `1` and stopped. Item 5 removes the loss.
- **Check time, and where eval would split.**
  - Cold, at a load of about 80, a full build's theorem checks take 163 s for `eval`, 113 s for `lower`
    and 67 s for `cli`. `Refine.antt` was not timed alone; it is inside `lower`'s 113 s.
  - Eval's trial check after a one-line code edit to `move_one` takes 73 s (load 105), and after a
    comment edit 21 s. Both pass AGENTS.md's 30 s.
  - Eval had 13,962 lines on `main`, past `tools/python/crate_size.py`'s budget of 10,000, and the machine
    adds 327 (2.3%).
  - If eval splits, the cut is its IR evaluator: `EvalIr.antt`, `eval_ir.rt`, `lemmas/Machine.antt` and
    their proofs, about 2,200 lines, as a crate above the builtins and the tree evaluator. Inside it,
    `move_one` could split into a push, a pop and a step, each with its own contract, so that an edit
    reproves one. No crate was split.

## Decide by

**Before whichever of these is built on `runner` first: M8's roots and collector, #664's fix, or M10's
first handler layer.** The draft's "before M8's first layer" still holds. M8 (#27) is open with none of its
items started, and its first item, the store's model, need not touch `runner`; its second, roots
("interpreter frames, globals, method tables"), is the one that needs the callers' frames as data. What
has landed on `main` since `7f00e9a` is #740's mutable-struct layers (#818, #820–#822): a heap of cells in
the `Process`, never collected, which needed no machine. The `#740` layers changed `EvalIr.antt` by 60
lines without touching `runner`, `apply`'s call branch, `run_callee` or `call_entry` (still so at
`941d256`), so the change does not grow week by week. It grows at once when one of the three threads
state through the recursion: #664's own design notes pick a fuel field copied through `call_entry` and
`returned_from`, which the machine would delete again.

What #740's mutable-struct heap did with calls, frames and roots (`main` at `941d256`):

- **Calls and frames: nothing.** A mutable instance is `ref decl cell name`, an index into
  `Process.heap : List Cell`. Cells are only appended (`alloc`), and `run_callee` swaps the whole process,
  heap included, into the callee and back.
- **It agrees with item 2.** One heap per run, carried by the running `Machine`'s process, is what lets
  `Suspended` hold no process. Nothing in the revised proposal is contradicted.
- **It already does part of item 8's "events carry bytes".** `print` materializes each ref into an
  immutable instance before printing (#822), so the trace holds bytes, not refs. `uncaught` still carries
  `Value`s, but every error text the CLI renders shows a ref's type (`type_of` of a ref is its name), never
  its fields. The rule bites only when an error first shows a value's contents.
- **It makes the roots argument wait for M8, not go away.** Nothing collects, so nothing needs roots yet.
  M8's collector will need every live ref: slots and SSA values of the running frame *and of every caller*,
  globals, cells, and an exception in flight. With recursion, the callers' frames are still Rust locals of
  `run_callee`. Cells are numbered by position, so a collector that frees cells needs a free list or
  renumbering (RFC 03).
- **Two new seams.** `materialize` has a fuel of its own (`print_fuel`), a second budget beside the run's,
  which item 6 should either charge to the run or state as a bounded side budget. And a user `show` method
  for a mutable type would make `print` call Julia: the first case of item 8's "builtins that call Julia"
  decision.

Today the change is `EvalIr.antt` and `eval_ir.rt` in part, `Calls.antt` rewritten, `Invariants.antt`'s
recursion measures removed, the CLI session for resumption, 5 lines of `Refine.antt` and 2 of `Front.antt`
(measured: `Refines` restated over the machine, bridged by `s_eval_ir-flat`), and nothing in `Walk.antt`.
The code's loop is 240 lines added to `eval_ir.rt`, at the same speed for `fib(25)` and a third of the
memory per call (measured, unproved). None of the research streams measured the late cost, and nor does
this review: it measures the early cost.

## Open questions

- Is depth 100,000 still the stated limit? Julia's is a property of the host: on 1.14.0-rc1 here,
  compiled simple recursion passes 400,000 levels, and the same function interpreted (`--compile=min`)
  stops at 3,901. In `verne`, fuel ends a recursion before 100,001 levels. With frames on the heap, the
  limit is a free parameter: the spike held ten million callers in 8 GB on an 8 MB thread, about 0.8 KB
  each. It could be raised, or stated as memory. *Follow-up: kept at 100,000 (Chosen in the follow-up);
  0.82 KB a caller, measured on the proved build.*
- What fuel does the CLI pass once one budget covers calls? Today's 10^6 per top-level statement would stop
  `fib(25)`. A large budget lets a runaway loop run for hours, so a time limit may be the honest bound.
  *Follow-up: 2^62 a statement, as quick fix 05; a killed runaway loses its output until item 5.*
- The 1 GiB thread has a second user: `main.rt`'s comment gives the front end's recursion over a file's
  top level (#310). The machine retires the thread for calls only.
- Should the tree evaluator `eval` stay recursive? (Suggested: yes; it is an M4 reference, see RFC 04.)
- Is an interactive REPL a real M11 goal? It decides how much of item 7 lands at once.
- Must Verne match Julia's output order when stdout is a *file*? Julia buffers there, so `2>&1` orders
  differently than on a pipe (quick fix 11 proposes: match the pipe, state the file case).
- Are tasks ever in scope? If yes, which switch points (`yield`, `wait`, channel ops, stream writes)?
- Builtins that call Julia mid-way: prelude Julia, or a continuation kind on the stack (item 8)?

## Related proposals

- **RFC 01, honest outcomes:** separates aborts (fuel, unsupported) from Julia exceptions; an abort is
  what skips this machine's handlers. Item 3 deletes `stop exhausted` (`returned_from`'s `out_of_fuel`
  case) and `out_of_calls`, which is RFC 01's item 3, "Fuel inside calls", done by the machine: a callee
  that runs out of fuel ends the run with `out_of_fuel`.
- **RFC 03, heap and state interfaces:** a spec heap that never collects, with roots as a spec function
  of this machine's `State` and collection only at `s_run`'s loop head. `main` now has such a heap in the
  `Process`.
- **RFC 04, reference semantics and coverage:** wants calls in `lower-refines`; that needs `reval` to have
  methods first, and then the stack-generic lemma of this RFC's spike.
- **RFC 08, fidelity charter:** what "the same output as Julia" means, including stream order. Its
  follow-up found `verne`'s fuel per frame: a callee starts with all the fuel its caller has left, and the
  caller loses none of it (`eval/src/eval_ir.rt:542-559` at `1bde1a2`). Item 3 removes this.
- **RFC 09, foreign surface and text:** its "interface" status for OS-level symbols goes through this
  RFC's effect requests, a soft dependency (`rfc/09`, RFC 09:244, 505-506). Item 5 builds the write half.
- **RFC 10, performance runway:** a second engine that enters and leaves frames, and fuel's shape, to be
  decided once with #664 (`review/rfc-10`, RFC 10:393-400). It names two shapes: (a) charge only at
  back-edges and calls, which needs a second measure for forward steps; (b) one unit a statement exactly,
  a fused block of `n` charging `n` at its entry. The machine keeps one unit a move and pops free, which
  is (b) as it stands; (a) would change `move`'s charge in one place.
- **Index (`docs/frontier/README.md`):** its line for RFC 02 ("before M8") stands. It could add "or before
  #664's fix or M10's handlers, if either comes first". **Quick fix 11** stands as written: its order needs no machine.

## Would become

A design note `docs/design/machine.md` and an epic-level issue placed before #664's fix and M8's
collector, closing or absorbing #664, with M10's handler work and #313's IO layer depending on it.

## Chosen in the follow-up

- **Shape.** As the review's item 2. `Machine` stays the running activation. `State = {code, pc, m,
  callers}` (`eval/specs/EvalIr.antt:575`) holds the callers innermost last, so the spec's
  `List Suspended` is the code's `Vec<Suspended>` read in order. A push is `cs ++ [x]`, and a pop takes the
  element at `length cs - 1`, as `Vec::push` and `Vec::pop` state them, with no `reverse`. `code` is 0
  for the run's own code and `b + 1` for body `b`.
- **Destinations.** `Dest = to_ssa i | to_place t` (`:530`). `deliver` (`:544`) puts a callee's value in
  statement `i`, or stores it as an assignment does, which can throw in the caller after the return.
- **Room.** 100,000 callers may wait (`room`, `:635`; the code's `ROOM`, `eval/src/eval_ir.rt:633`). A
  call tests it as `length callers < lim`, that is, as room left. RFC 01's review treats the depth limit
  as an uncatchable limit and gives no number, so the number stays. Each waiting caller takes 0.82 KB,
  measured, so a full room is about 82 MB. It could be raised, or stated as memory.
- **The CLI's budget.** 2^62 moves a top-level statement, calls included (`cli/src/lib.rt:37`,
  `cli/specs/Lib.antt:76`): quick fix 05's "unlimited". Even at 10^7 moves a second, faster than any loop
  timed here, 2^62 moves take about 14,000 years. So a runaway loop runs until it is killed, as in Julia.
  Unlike Julia, it prints nothing before it is killed, until item 5 streams the trace. Tests keep small
  budgets (`lower_tests.rt` passes 10^6).
- **`print_fuel`.** A stated side budget (2^60, `eval/specs/Reflect.antt:297-298`), not charged to the run.
  It bounds `materialize`'s recursion over a value's depth and position, which no heap that fits in
  memory reaches. Charging it would change the per-move law, which is RFC 10's to set.
- **Writes** stay trace events.
- **Fuel's shape** is not settled here; it is RFC 10's. The machine keeps one budget, one unit a move,
  and pops free.

## Follow-up work

The RFC is complete when `eval_ir_in` itself runs on the proved stack machine, with one fuel budget and
depth stated as room left, lowering's theorem is stated over that machine, a run's output streams from a
resumable run, and the proved build's speed and memory are measured.

1. [x] **Port the spec spike to `main`.** Bring `eval/lemmas/Machine.antt` (the machine beside today's
   `runner`, with `s_step-none`, `s_run-flat`, `s_eval_ir-flat`, `move-above` and `s_walk-above`) and the
   restated `Refines` onto `main`. Since `7f00e9a`, #740 changed `EvalIr.antt` by 60 lines (`apply_type_m`,
   `new_m` and `new_cell`, the heap), `Refine.antt` by 248 and `Front.antt` by 19 (`Matches` gained the
   heap), none of it in `runner`, `apply`'s call branch or `call_entry`. `Machine.antt`'s copy of `apply`
   follows `main`'s.
   - Starts from: `c1c4a3a` (`spike: eval_ir as a stack machine beside the recursive runner`) and `1225a5d`
     (`spike: lower-refines restated over the stack machine`).
   - Forecast: the review took two builds for the spike and one for the restatement. On `main`, one to
     three builds of `eval` and `lower` **[inferred]**.
   - **Done when:** `bazel build //crates/verne/eval` and `bazel build //crates/verne/lower` prove it on
     `main`, and the nine plants in `reviews/02/plants.json` and `reviews/02/plants-lower.json` are refused
     again.
   - **Done** (`2cd0792`): both build on `4b500b9`, with no conflict, and again on `1bde1a2`. The nine
     spike plants were not rerun; item 2's twelve cover the machine's contracts.
2. [x] **Prove the code's stack loop, beside the recursion.** Port the code half to `eval/src/eval_ir.rt`:
   `Dest`, `Suspended`, `s_apply`, `s_user_call`, `s_call`, `s_step`, `deliver` and `s_run`. Leave
   `eval_ir_in` on `run_from`, and the CLI's `FUEL`, as they are in this item. Give each copy the contract
   of its `Machine.antt` definition, and give `s_run` one loop invariant over the `State`, its
   `Vec<Suspended>` read as the spec's `List Suspended`. The copies follow `main`'s `step`, which gained
   `new_cell` for mutable instances (#820).
   - Starts from: `7df0e53` (`spike: eval_ir_in over an explicit stack of callers, unproved, for timing`),
     without its `eval_ir_in` and `FUEL` hunks.
   - Forecast: the RFC says "one loop invariant over `State`, stated by `s_run`, replaces `run_from`'s", and
     that the copies' contracts are those of `Machine.antt`'s `s_call_with` and `s_apply`. It gives no line
     count. 200–400 lines of proof and four to eight builds **[inferred]**.
   - **Done when:** `bazel build //crates/verne/eval` proves `s_run` and the copies, with a planted bug
     refused for each new contract, among them the absolute depth test (`length callers < depth`) and a pop
     that charges fuel.
   - **Done** (`33601eb`, `9ad372b` after #864, `facc976`): the machine's definitions in
     `eval/specs/EvalIr.antt`, 372 lines of code in `eval_ir.rt`, inside the stop rule's bounds; twelve
     plants refused (Experiment).
3. [x] **Run `eval_ir_in` on the machine, and delete the recursion.** `eval_ir_in`'s spec becomes `s_run`
   over the process's bodies. The machine's definitions move from `eval/lemmas/Machine.antt` into
   `eval/specs/` (into `EvalIr.antt`, or a spec file of their own), since a reader trusts `specs/`.
   `runner`, `depth` and `run_callee` go, with the seven recursion measures `8 * d + k` (`eval/proofs/Invariants.antt:274-296` at
   `4b500b9`) and `runner-pos` and `callee-runs`; `eval/proofs/Calls.antt` is rewritten. Under one budget, today's
   `FUEL = 1000000` per top-level statement would stop `fib(25)`, so the CLI's budget changes in
   `cli/src/lib.rt` and `cli/specs/Lib.antt` (the spike used 10^10). `lower/src/run.rt` and
   `lower/specs/Run.antt` call `eval_ir_in` by name, and need no change while its signature stays
   **[inferred]**. The 1 GiB thread stays, for the front end's recursion (#310).
   - Starts from: the `eval_ir_in` and `FUEL` hunks of `7df0e53`.
   - Forecast: the RFC forecasts "about 150 lines of `EvalIr.antt`" changed, "as does most of
     `Calls.antt`" (196 lines). Three to six builds of `eval`, `lower` and `cli` **[inferred]**.
   - **Done when:** `eval`, `lower` and `cli` prove with no `runner` and no recursion measure left; every
     program under `tests/conformance/` prints the same from the proved `verne` as from `main`'s, or is
     listed in the RFC with the reason; and the RFC states the CLI budget chosen, and why.
   - **Done** (`cca07a3`): all three prove, and their tests pass; 107 conformance programs agree; the
     budget is in Chosen in the follow-up. The forecast held: 154 lines of `EvalIr.antt` out and 79 in, and
     `Calls.antt` from 196 lines to 38, in four trial runs and one build after the drafts were applied.
4. [x] **Measure the proved machine.** Rerun the review's timings (`reviews/02/timing/timing.sh`) on proved
   builds: `fib(25)`; depth 99,990, its time and peak memory; the deepest recursion on an 8 MB thread; and
   how long a runaway loop runs under the chosen budget. Time the `eval` and `lower` checks, with a cold
   `Refine.antt` check, which the review didn't take.
   - Starts from: `reviews/02/timing/`, `reviews/02/verne_big/` and `reviews/02/verne_small/`.
   - Forecast: one build per binary and about an hour of timing **[inferred]**.
   - **Done when:** the RFC replaces the unproved spike's numbers with the proved build's, marked measured,
     and says whether "the same speed for `fib(25)`, a third of the memory per call" still holds.
   - **Done** (`3c164a8`, and the raw runs in `timing/results-proved.txt`): it holds, at 29% of the
     memory (Experiment). Eval's reproof passes 30 s; where it would split is in Experiment.
5. [ ] **Stream the trace from a resumable run.** Let `s_run` stop after a given number of moves and return
   its `State`. Prove, over Verne's machine, the toy's two lemmas: `go-split` (a run in chunks is the run at
   once) and `go-grows` (a run only adds to the trace), the second for every process update through
   `run_builtin`. Then make the CLI write the trace's new part after each chunk (`cli/src/session.rt`,
   `cli/specs/Session.antt`, `cli/verne/src/main.rt`), and prove the driver's IO contract with the
   `Own`/`Copying` framework of Rattle's `tests/programs/cat`. stderr needs #556's `Kept`, or `cat`'s
   framework. Reads stay out: Verne has no builtin that reads yet, so `Blocked` and `resume` wait for one
   **[inferred]**.
   - Starts from: `f1c1f52` (`spike: the IO half, a toy machine with a total step and a partial driver`), as
     the model. Its crate stays in `reviews/02/io/`.
   - Forecast: the RFC gives none. The toy took 117 lines of code, 60 of spec and 66 of proof. On Verne's
     machine, 300–600 lines and four to eight builds before #864; after it, 150–300 lines and three to
     five builds **[inferred]**. The trace is now a Writer told through `process_trace`
     (`eval/specs/Process.antt:165-188`), and every builtin's output goes through `run_builtin_at`
     (`eval/specs/Reflect.antt:309-315`). So `go-grows` is one facts `Keeps` argument over `tell_at`, the
     trace's new part is Writer's `told` (`facts/lemmas/Writer.antt:43`), and `go-split` fits
     `foldM-append` (`facts/lemmas/Control.antt:136`). Under the 2^62 budget a killed runaway prints
     nothing (measured), so this item is the CLI's next step.
   - **Done when:** `eval` proves `go-split` and `go-grows` for Verne's `s_run`, and `cli` proves the
     chunked output equal to today's whole output, with a plant refused for each; `println(1); while true
     end` writes `1` before the run ends; and every conformance program prints the same.
6. [ ] **Name the throw conclusion in `Refine.antt`.** Add `Unwinds` ("ends with `y`"), and route the
   explicit `ended (finished (thrown …` conclusions (22 at `7f00e9a`, 23 at `4b500b9`; `Sim` at
   `Refine.antt:149`) through one lemma, as the Proposal's item 9 says.
   - Starts from: nothing on the branch.
   - Forecast: the RFC gives none. Under 150 changed lines and one or two `lower` builds **[inferred]**.
   - **Done when:** `bazel build //crates/verne/lower` proves it, and `Refine.antt` states a thrown run's
     conclusion only through `Unwinds`.

**Depends on:** nothing has to land first. Item 3 is #664's fix in effect (one budget through calls), so it
must come before anyone builds #664's fix, M8's roots or M10's handlers on `runner`: that is the RFC's
deadline. Item 3 is done on `rfc/02` (`cca07a3`), so the deadline now falls on landing it. Quick fixes 04 and 05 change the same `FUEL` and #664's text, and quick fix 11 the same session;
whichever lands second follows the other. RFC 01's depth-limit decision informs item 3's limit, but doesn't
block it. #740's later layers keep changing `EvalIr.antt`, `eval_ir.rt` and `Refine.antt`, so each item
starts from the newest `main`.

**Touches:** `eval/lemmas/Machine.antt` (new), `eval/specs/Lemmas.antt`, `eval/specs/EvalIr.antt` (or a new
`eval/specs/Machine.antt`), `eval/src/eval_ir.rt`, `eval/proofs/EvalIr.antt`, `eval/proofs/Calls.antt`,
`eval/proofs/Invariants.antt`, `eval/README.md`; `lower/proofs/Refine.antt`, `lower/proofs/Front.antt`;
`cli/src/lib.rt`, `cli/specs/Lib.antt`, `cli/README.md`, and for item 5 `cli/src/session.rt`,
`cli/specs/Session.antt`, `cli/proofs/Session.antt` and `cli/verne/src/main.rt`; `docs/frontier/reviews/02/`.
Not `eval/lemmas/Walk.antt`, which the spike left alone, nor `lower/specs/Run.antt` **[inferred]**.
Item 3 also changed comments in `lower/specs/Reval.antt`, `lower/src/lower_tests.rt` and
`docs/design/dispatch.md`.

## Review: claims checked

Against `7f00e9a` and Julia 1.14.0-rc1, 2026-12-23. "Measured" rows ran the `verne` binary built from
`main` that morning, or the reference Julia.

**Rechecked at `1bde1a2`** (`origin/main` after #864, which the follow-up rebased onto), 2026-12-23. Every
verdict stands. Lines moved:

- #1: `Machine` at `EvalIr.antt:53`, `Process` at `Process.antt:82`.
- #2: `lower-refines` at `Refine.antt:4938`, `Refines` at `:4922`.
- #3, #15, #16: `depth` at `EvalIr.antt:490-491` (comment `:488-489`), `runner` at `:496-498`.
- #4, #17: `run_callee` at `eval_ir.rt:542-566`; spec `apply`'s pending `returned_from` at `EvalIr.antt:230`.
- #18: `interpret_deep`'s thread at `cli/src/lib.rt:346`; `main.rt:97` unchanged.
- #19: `f - 1` at `eval_ir.rt:889`; `FUEL` at `cli/src/lib.rt:37`.
- #23: 544, 982, 196 and 75 lines.
- #24: `Refine.antt:152`; 4,978 lines; still 23 `ended (finished (thrown …`.
- #25: `Supp`'s `⊥` forms from `Refine.antt:4572`; `runner none` at `EvalIr.antt:503-512`, `eval_ir` at `:521`.
- #29: `step_with`'s `call` and `assign` at `EvalIr.antt:445,447`.
- #34: `Agree` at `Refine.antt:103`.
- #35: `run_builtin` at `Reflect.antt:320`, now an instance of `run_builtin_at` (`:309`).
- #36: `uncaught` at `Process.antt:47`.
- #21 unchanged. The seven recursion measures are at `eval/proofs/Invariants.antt:277-295`.

After item 3, #3, #4, #15–#17, #19 and #29 describe code that is gone from `rfc/02`: no `runner`,
`depth`, `run_callee` or recursive `run_from` remains in the code, and `step_with` takes no runner.

| # | Claim | Verdict | Evidence |
|---|---|---|---|
| 1 | A `Machine` holds one frame, the `Process` (globals, definitions, type store, trace) and the world | confirmed | `EvalIr.antt:45-53`; `Process = {globals, trace, defs, bodies}` (`eval/specs/Process.antt:71-77`); `main` adds `heap` (#818) |
| 2 | `lower-refines` ties `eval_ir` to `reval` | confirmed | `Refine.antt:5038`; `Refines` is over `eval_ir` (`:5022-5026`) |
| 3 | A user call runs the callee one level down through `runner`, up to 100,000 deep, on a 1 GiB thread | confirmed | `EvalIr.antt:493-501`; `cli/verne/src/main.rt:97` |
| 4 | `run_callee` swaps only the process in; caller's frame and evaluated arguments sit in Rust locals; nothing in the spec `Machine` holds them | confirmed | `eval_ir.rt:602-627`; spec `apply` passes `call_entry body (fv ∷ xs) m2` (callee frame only) and keeps `m2` in the pending `returned_from … m2` (`EvalIr.antt:220`) |
| 5 | #27 lists "interpreter frames" as roots | confirmed | #27 checklist: "Roots: interpreter frames, globals, method tables" |
| 6 | Julia's interpreter does `try` with `setjmp` | confirmed, incomplete | `src/interpreter.c:701,709` at `v1.14.0-rc1`; it also nests `eval_body` per `enter` and per call (`:703,711,978,1037,1060`): Julia's interpreter recurses natively |
| 7 | A callee doesn't hand back fuel; total work unbounded while any single loop is capped | partly | Bounded, but only exponentially (`T(f) ≤ 1 + 2·T(f-1)`) and by depth. Measured: `outer(200, 50000)` ran 10⁷ loop iterations (about 5×10⁷ statements) under one 10⁶ budget, 72.6 s |
| 8 | With one `run` loop, one budget holds by construction | confirmed | spike `s_run` counts every move, callees included |
| 9 | Nothing appears until the program ends; `readline` has no answer | confirmed | `cli/src/session.rt:41-54`; `session` gets the file's bytes only (`:84`) |
| 10 | An abort loses all output | partly | Only a host abort (kill, host stack overflow, memory). Measured: `println(1); while true end` prints `1`, then `ERROR: verne ran out of fuel` |
| 11 | Base's `print` takes the stream's lock | confirmed | `base/strings/io.jl:32-39` at `v1.14.0-rc1` |
| 12 | A 1 GiB thread isn't available on wasm or embedded targets | unchecked | Plausible; not checked in this review |
| 13 | #344 §5.6 recommended a stack of frames in the machine state | confirmed | #344 §5.6: "Calls in M7: a stack of frames inside the machine state, not Rattle recursion" |
| 14 | #336 adopted the frame and `step`, not the stack or handlers | confirmed, incomplete | #336 checklist: "a frame … a step function (#372); the handler stack waits for M10". The recursion came later, by choice: #654 layer 4c-3, "the recursion kept structural for AnTT" |
| 15 | `runner` at `EvalIr.antt:499-501`, `thrown stack_overflow` at depth zero | confirmed | `EvalIr.antt:499-501` |
| 16 | `depth = 100000` at `EvalIr.antt:494-495` | partly | Lines `493-494` (comment `491-492`); `483-484` on `main` |
| 17 | `run_callee` at `eval_ir.rt:602-627`, as described | confirmed | `eval_ir.rt:602-627` |
| 18 | The 1 GiB thread at `cli/src/lib.rt:344` and `cli/verne/src/main.rt:97` | confirmed, incomplete | Both; `main.rt`'s comment gives the front end's recursion (#310) as its reason, so removing call recursion alone may not retire it |
| 19 | `run_from` passes `f - 1` (`eval_ir.rt:929`); `FUEL = 1000000` (`cli/src/lib.rt:35`) | confirmed | Both lines |
| 20 | A 100,000-iteration loop in one function runs out of fuel | confirmed | Measured: `inner(100000)` out of fuel, `inner(50000)` prints `50000` |
| 21 | `ran` (`session.rt:41-55`) pushes stdout, then stderr, then the exit | confirmed | `session.rt:41-54` |
| 22 | With `2>&1` on a pipe Julia prints `1`, the warning, `2`; `verne` prints `1`, `2`, the warning | confirmed | Measured, quick fix 11's program; Julia to a file: warning, `1`, `2`. The warning is a lowering log between statements, so the trace already orders it |
| 23 | Sizes: 547, 1,022, 196, 75 lines | confirmed | `wc -l` at `7f00e9a`; `main`: 537, 981, 196, 75 |
| 24 | `Sim … (rv.threw y)` at `Refine.antt:149`; 5,078 lines; 22 `ended (finished (thrown …` | confirmed | All three; `main`: 5,175 lines |
| 25 | `Supp` is `⊥` for the five definition forms (`Refine.antt:4711-4716`); user calls aren't covered | confirmed | Comment at `4711`, forms at `4712-4716`; also `eval_ir` itself runs `runner none` (`EvalIr.antt:512,515`; `eval_ir` at `:525`) |
| 26 | Proving calls once over the final machine costs less than over `runner` and again | partly | Neither proof can start before `reval` has methods (RFC 04). Over the machine, calls need the stack-generic lemma (spike: `move-above`, `s_walk-above`) |
| 27 | `jl_setjmp` at `src/interpreter.c:701` | confirmed | `:701` and `:709` |
| 28 | On 1.14 a `println` switches tasks on a pipe or pty, not on a file | confirmed | Measured, probe `y.jl`: pipe `true`, pty (`script`) `true`, file `false` (and `x` printed at exit) |
| 29 | `step` is frame-local "as `step_with` is now" | wrong | `step_with` runs callees through its runner argument (`call` and `assign` at `EvalIr.antt:450,452`, `apply`'s body run at `:220`). Frame-local only for statements other than calls into bodies; the spike's `s_step` is frame-local by its type |
| 30 | Most builtin-only statement proofs and most of `Refine.antt` survive if `step` stays frame-local | confirmed, for item 2's shape | Measured: `Refines` restated over the machine's run changed 5 lines of `Refine.antt` and 2 of `Front.antt`, and `lower` builds; every other lemma is unchanged, since `Refine.antt` uses only `step`, `walk` and `Machine`. Under the draft's `Machine = {task, process}`, 186 lines name `Machine.frame`, `put_value`, `put_slot` or `with_process` (not run) |
| 31 | `StackOverflowError` as `call` when `length stack = depth` | partly | Works, but the stack-generic lemma then needs a side condition; stated as room (`lim + length k`) it holds outright (spike: `move-above`, `s_walk-above`) |
| 32 | `Activation.result_stmt` is where the callee's value goes | wrong | 1.14 lowers `y = g(-x)` to `_7 = (%7)(_2)` (`code_lowered`), an assignment with a call on the right; verne's IR has `assign t (rhs_call xs)`. A store to a global can fail after the return |
| 33 | `Control` gains `leave n` and `pop_exception k` | partly | 1.14's `:leave` names enter statements (`Expr(:leave, %3, %1)`), from which the interpreter counts `n`; `EnterNode` carries a `scope` that a handler must restore |
| 34 | Effects as requests; #313's contract becomes "the calls it makes are the requests, in order" | partly | Fits #313's planned prefix invariant over the log (Rattle `tests/programs/cat`). But writes as requests leave the trace that `Agree` (`Refine.antt:100`) and `Refines` compare, changing lowering's theorem; keep writes as events |
| 35 | `run_builtin` is the single seam today (#740) | confirmed | `eval/specs/Reflect.antt:67`, "the function by which every evaluator runs a builtin" |
| 36 | `uncaught` carries `Value`s that the CLI renders later | confirmed | `uncaught : Exception → Event` (`Process.antt:43`); `MethodCandidates` holds the arguments; rendered by `stderr_report` after the run. `ref` values exist on `main` (#820) |
| 37 | Interaction trees need coinduction, which AnTT doesn't have (it has W-types) | partly | No coinduction in the kernel, but M-types in the library: `std.M`, `std.M.Indexed` (`antt/docs/primer.md:99`, `overview.md:39`) |
| 38 | Three streams estimate the late cost at several times the early one; none measured | partly | None measured, and none gives a multiple: heap "very high" (qualitative), control "the same, plus a proof of calls built on `runner`, plus handler cases stated twice", proofeng "rewrites `walk`, `Sim`, `invoke-sim`, `call-walks`" (wrong under item 2) |
| 39 | Five of the nine streams reached this independently | confirmed | heap R1, control R3/P1, foreign R1/RFC A, perf R2, proofeng R3; heap and proofeng (R3a) proposed callers beside the frame, control the `Task` shape |
| 40 | Decide before M8's first layer | confirmed, still open | M8 (#27) is open with no item started; its roots item is the one that needs the machine. What landed since `7f00e9a` is #740's mutable-struct heap (#818, #820–#822), without the machine and without touching `runner`, `apply`'s call branch or `run_callee`. #664's fix or M10's handlers may come first |
| 41 | (Open question) is 100,000 still the limit | answered | Measured, Julia 1.14.0-rc1: compiled `f(n) = n == 0 ? 0 : 1 + f(n-1)` passes `f(400000)`; with `--compile=min` the deepest is 3,901. `verne`: fuel ends `d(100001)` first |
