# RFC 02: The machine: frames, roots, handlers and effects as data, before M8

> **Verdict: pending review.** Brief: [../reviews/02-the-machine.md](../reviews/02-the-machine.md).

*Scratch draft, 2026-12-23, against `main` at `7f00e9a`. Not a decision. Paths without a prefix are under
`crates/verne/`; line numbers are at `7f00e9a`. Research behind it, in `docs/frontier/research/`: heap
(R1, P2), control (R3–R7, P1, P3), foreign (R1, RFC A), perf (R2, R6, P1), proofeng (R3, R5, P2). Five of
the nine streams reached this independently.*

## Context

Verne is Julia 1.14's core, written in Rattle (a verified language) with specs and proofs in AnTT. A
program is lowered to IR and run by `eval_ir`, whose spec is `eval/specs/EvalIr.antt` and whose code is
`eval/src/eval_ir.rt`. A `Machine` holds one frame (slots and SSA values), the `Process` (globals,
definitions, the type store, the output trace) and the world age. `step` runs one statement; `run_from`
loops over statements. Lowering's theorem `lower-refines` (`lower/proofs/Refine.antt:5038`) ties `eval_ir`
to `reval`, the resolved-tree evaluator.

Milestones involved (`docs/SPEC.md:244-256`): **M7** functions and dispatch (landing now, #740), **M8**
heap and arrays (the collector, `Vector`, `String`), **M10** exceptions and text (`try`/`catch`, stack
traces, `show`), **M11** modules and the CLI (a REPL), **M12** metaprogramming (macros that run during
lowering).

## Problem

`eval_ir` keeps the caller's state on Rattle's native stack. A user call runs the callee in a fresh
`Machine` one level down, through `runner`, recursively, on a 1 GiB thread, up to 100,000 calls deep.
Seven things on the roadmap need that state as data, and each will otherwise thread through the
recursion separately:

| Need | Why the native stack fails it |
|---|---|
| **GC roots (M8, #27)** | `run_callee` builds a new `Machine`, swaps only the process in, and recurses. The caller's frame and the evaluated callee and arguments sit in Rust locals. No collector given today's `Machine` can see them. #27 lists "interpreter frames" as roots, and nothing in the spec holds them. |
| **Handlers (M10)** | `try` across calls must unwind frames. With recursion, every frame level re-implements the unwinding. Julia's interpreter does it with `setjmp`, which Rattle doesn't have. |
| **Fuel through calls (#664)** | A callee starts with the caller's remaining fuel and doesn't hand back what it spent, so total work is unbounded while any single loop is capped. With one `run` loop, one budget is true by construction. |
| **Streaming IO, stdin, a REPL (M10, M11)** | The CLI's `session` returns all output after the run, under a total evaluator that can't read. Nothing appears until the program ends, `readline` has no answer, and an abort loses all output. A resumable `run` that returns `Blocked(request, machine)` fixes all three. |
| **Stack traces (M10)** | A trace is a `map` over the stack, captured at `throw`. |
| **Tasks (a non-goal, but)** | Base's `print` takes the stream's lock and can wait behind the write. With frames as data, a task is a saved stack and `yieldto` swaps two lists. |
| **A second engine (#353), portability (#101)** | Tiering, caches and compiled code need frames to enter and leave. A 1 GiB thread isn't available on wasm or embedded targets. |

#344's spike recommended exactly this (§5.6, "a stack of frames inside the machine state, not Rattle
recursion"). #336 adopted the frame and `step`, but not the stack or the handlers.

## Evidence

- **Calls recurse in the spec.** `runner` (`eval/specs/EvalIr.antt:499-501`) runs a method body
  `run_from_with (runner bs k) …` one level down, and returns `thrown stack_overflow` at depth zero.
  `depth = 100000` (`EvalIr.antt:494-495`), "which a 1 GiB stack (the binary's session thread) allows
  with margin, at about 3 KB a level". *Rechecked.*
- **And in the code.** `run_callee` (`eval/src/eval_ir.rt:602-627`) builds
  `Machine { frame: …, process: empty_process(), world: m.world }`, swaps the process in, calls
  `run_from(body, fuel, 1, &mut callee, depth - 1, bodies)` and swaps it back. The caller's frame stays
  in the caller's Rust locals. *Rechecked.*
- **The 1 GiB thread.** `cli/src/lib.rt:344` (`interpret_deep`) and `cli/verne/src/main.rt:97` run the
  session under `thread::join_with_stack(1 << 30, …)`. *Rechecked.*
- **Fuel.** `run_from` passes each step `f - 1` (`eval_ir.rt:929`), and `run_callee` runs the body with
  that budget; the caller's count doesn't go down by what the callee used. The CLI gives each top-level
  statement `FUEL = 1000000` (`cli/src/lib.rt:35`). A 100,000-iteration loop in one function runs out of
  fuel today (`verne` binary built from `main` on 2026-12-23). *Rechecked.*
- **Output is collected, then emitted.** `ran` (`cli/src/session.rt:41-55`) runs the program into a
  buffer and pushes `Effect::Write(1, printed)`, then `Effect::Write(2, err)`, then `Effect::Exit`. With
  `2>&1` on a pipe, Julia prints `1`, a soft-scope warning, `2`; `verne` prints `1`, `2`, the warning
  (`docs/frontier/quick-fixes/11-stream-interleaving.md`). *Rechecked.*
- **Size of what changes now.** `EvalIr.antt` is 547 lines, `eval_ir.rt` 1,022, `eval/proofs/Calls.antt`
  196, `eval/lemmas/Walk.antt` 75. *Rechecked.*
- **Throw conclusions in the refinement proof.** `Sim … (rv.threw y)` (`lower/proofs/Refine.antt:149`)
  says the IR run *ends* with `thrown y`; `Refine.antt` (5,078 lines) has 22 explicit
  `ended (finished (thrown …` conclusions. *Rechecked.*
- **The refinement doesn't cover calls yet.** `Supp` is `⊥` for all five definition forms
  (`Refine.antt:4711-4716`), so user calls aren't in `lower-refines`. Proving calls once, over the final
  machine, costs less than proving them over `runner` and then again. *Rechecked.*
- **Julia.** `print(io::IO, x)` takes `lock(io)` (`base/strings/io.jl:32-37` at `v1.14.0-rc1`); Julia's
  interpreter catches with `jl_setjmp` (`src/interpreter.c:701`). *Rechecked.* On 1.14 a `println`
  switches tasks when stdout is a pipe or pty but not when it is a file. *From the control report §2.3,
  unchecked.*

## Proposal

```
Activation = { code, pc, frame, world, result_stmt, handlers : List Handler }
Handler    = { catch_pc, exc_depth }
Task       = { stack : List Activation, excs : List (Value × Trace) }
Machine    = { task : Task, process : Process }
Control    = next | jump l | returned v | call body args | enter l | leave n | pop_exception k
step       : Machine → Step                                  -- frame-local, as `step_with` is now
run        : ℕ → Machine → Done (Outcome × Process) | Blocked (Request × Machine)
```

1. **The stack is in the spec,** not only in the code. The collector's claim quantifies over roots, and
   handlers and tasks are semantic, so a code-only stack proved equal to a recursive spec would push the
   invariant into every later proof.
2. **`step` stays frame-local** and returns `Control`. Only `run` pushes and pops activations. Most
   builtin-only statement proofs, and most of `Refine.antt`, should then survive. That is unverified, and
   it is what the experiment measures.
3. **Throw:** take the innermost handler of the top activation; if there is none, pop and repeat. Pops
   cost no fuel. An abort (RFC 01) skips handlers.
4. **`StackOverflowError`:** `call` when `length stack = depth`. That is a number in the state, not a
   property of the host.
5. **One fuel budget per run (#664),** charged per step, or only at back-edges and calls so later engines
   can compile straight-line code freely (RFC 10). The CLI passes a practically unbounded budget; tests
   pass small ones.
6. **Effects are requests.** `write` and `read` leave the machine as `Blocked(request, machine)`.
   `resume(machine, reply)` continues. A run's meaning is a function of the program and its replies. The
   binary is a small partial loop: step, perform, resume. #313's contract becomes "the calls it makes are
   the requests, in order". Writes may be batched for speed, with a proof that each stream's
   concatenation is unchanged.
7. **Rules that keep it open:**
   - **Builtins are leaves.** A Rattle builtin never calls back into Julia (no native recursion into
     `show`, `==`, `iterate` or `convert`). A callback is prelude Julia or a `Control.call` request.
     `run_builtin` is the single seam today (#740).
   - **Live values have a home.** At any point that can re-enter `run`, every live `Value` is in a slot,
     an SSA value, an activation or the exception stack. Collect only at safe points, the head of `run`'s
     loop, where this holds (RFC 03).
   - **Events carry bytes.** `uncaught` currently carries `Value`s that the CLI renders later. Once values
     are handles, a REPL or a logged `catch` would report mutated contents. Render when the event is
     emitted.
   - **Per-task state lives in `Task`**: frames, handlers, the exception stack, world age, and later
     `ScopedValue` scope and the RNG. Then adding tasks doesn't split records in every proof.
8. **Name the throw conclusion in `Refine.antt`.** Define `Unwinds` now to mean "ends with `y`", and make
   node lemmas propagate it. At M10 only its definition and a few lemmas change.

## Alternatives

- **Keep recursion; return `thrown` through `runner` and handle `try` per frame.** The smallest change
  for M10 exceptions. It gives no roots, no traces without a shadow stack, no streaming and no tasks, and
  depth stays tied to the host.
- **Recursion with a root set passed down, plus a frame lemma** ("a run never changes objects reachable
  only from the extra roots"). A smaller diff with a subtler invariant, and it doesn't help resumption.
- **The stack only in the code, the spec recursive** (the perf report's P1), proved equal by an invariant
  relating the stack to pending recursive calls. Cheaper now, but the GC and handler claims want the stack
  in the spec, so it would be redone at M8.
- **A full CEK machine over `Expr`.** Rejected: IR is already the form Julia and a future JIT use.
- **Interaction trees or effect handlers in the spec.** That needs coinduction, which AnTT doesn't have
  (it has W-types instead), for little gain over requests and resume.

## Experiment

One session, in a scratch copy:

1. Restate `walk` and `run_from-walk` (`eval/lemmas/Walk.antt`) over a `Machine` with a stack, with
   `Control.call` and `returned` added and no handlers. Re-check the builtin-only simulation lemmas of
   `Refine.antt` against it.
2. **Measure:** the lines of `Refine.antt`, `Calls.antt` and `Walk.antt` that fail; the check time before
   and after; `fib(25)` speed; and the deepest recursion reached without a 1 GiB thread.

A second, independent session for the IO half: a toy machine (print, read line, call, return) with
explicit frames, a `#![total]` `step` and a partial driver over `StdinSession`/`StdoutSession`. Check that
"the writes are the requests in order" proves, and whether `Kept` accepts it with stderr (#556).

**Supports the proposal:** most builtin-only lemmas survive unchanged (the forecast is that the failures
are confined to call and return), `fib(25)` is within about 20% of today, and depth no longer needs the
1 GiB thread. **Refutes or reshapes it:** a large share of `Refine.antt` fails because `step` can't stay
frame-local, or the checker slows sharply; then the code-only stack with a recursive spec (the third
alternative) is the better trade until M8.

## Decide by

**Before M8's first layer.** Today the change is `EvalIr.antt` and `eval_ir.rt` in part, `Calls.antt`
rewritten, `Walk.antt` and `Invariants.antt` restated, the CLI session, and whatever `Refine.antt` needs
(unknown until the experiment). Later, the same work comes after M8's roots, M10's handlers, M11's REPL and
M12's macro-during-lowering calls have each threaded through the recursion, plus a refinement proof for
calls done twice. Three research streams estimate the late cost at several times the early one; none of
them measured it.

## Open questions

- Is depth 100,000 still the stated limit?
- Should the tree evaluator `eval` stay recursive? (Suggested: yes; it is an M4 reference, see RFC 04.)
- Is an interactive REPL a real M11 goal? It decides how much of item 6 lands at once.
- Must Verne match Julia's output order when stdout is a *file*? Julia buffers there, so `2>&1` orders
  differently than on a pipe (quick fix 11 proposes: match the pipe, state the file case).
- Are tasks ever in scope? If yes, which switch points (`yield`, `wait`, channel ops, stream writes)?

## Related proposals

- **RFC 01, honest outcomes:** separates aborts (fuel, unsupported) from Julia exceptions; an abort is
  what skips this machine's handlers.
- **RFC 03, heap and state interfaces:** a spec heap that never collects, with roots as a spec function
  of this machine and collection only at `run`'s loop head.
- **RFC 04, reference semantics and coverage:** wants calls in `lower-refines`; doing that once, over
  this machine, is the saving claimed here.
- **RFC 08, fidelity charter:** what "the same output as Julia" means, including stream order.
- **RFC 10, performance runway:** charging fuel only at back-edges and calls, and a second engine that
  enters and leaves frames.

## Would become

A design note `docs/design/machine.md` and an epic-level issue placed before M8's first layer, closing or
absorbing #664, with M10's handler work and #313 depending on it.
