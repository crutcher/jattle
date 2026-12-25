> **Research report, stream "control".** Written 2026-12-23 by a Sonnet research agent, read-only against `main` at `7f00e9a`, and kept as written. Claims marked **[memory]** or **[inferred]** were not checked. The proposals in `../rfcs/` say which claims were rechecked. Paths into the agent's scratch folder now live under `probes/control/`, scripts only: large outputs and downloaded papers were left out.

# Control: explicit-stack evaluation, exceptions, tasks, stack traces

Marks: unmarked = read in the cited file, page or paper, or observed by running `julia +1.14.0-rc1`; **[memory]** = my knowledge, not reopened; **[inferred]** = my conclusion. Verne paths are under `crates/verne/`; Julia paths are in a Julia checkout at v1.14.0-rc1. Probe programs are in [probes/control/](probes/control/).

**Bottom line.** Move `eval_ir` to an explicit stack before M10, and before the refinement theorem covers user-function calls. But the sharpest problem is smaller and more urgent. Running out of fuel and "not supported" are ordinary `Exception` values today. The first `catch` would swallow them, which breaks both fuel monotonicity and SPEC's "never different behaviour".

## 1. Where Verne stands

**The evaluator.**
- `eval/specs/EvalIr.antt` runs a `Machine {frame, process, world}`. `step_with` runs one statement and yields `Control` = `next | jump | returned`, or fails (lines 316-319, 449-472).
- `run_from_with` iterates on fuel (lines 476-488).
- A user call recurses: the opaque `runner` runs the body one level down (lines 499-501), to `depth = 100000` (494). The binary uses a 1 GiB thread (`cli/src/lib.rt:344`, #663).
- A callee gets the caller's remaining fuel `f`, but what it spends is not returned (#664, open). The comment at 496-498 says a method that never ends runs out of fuel. Total work across sibling calls is still unbounded by the budget **[inferred]**.
- There is no handler stack. #344's report (suggestion 6, §5.6) proposed `Frame{pc, slots, ssa, handlers}`, a frame stack inside the machine, and a `step` function. #336 took the frame and `step`, but not the handlers or the frame stack.

**Exceptions.**
- `base/specs/Lib.antt:95-125`: `data Exception` is a closed enumeration (`divide_error`, `method_error`, `stack_overflow`, `unsupported`, `exhausted`, `error_exception`, ...). `Outcome = ok Value | thrown Exception`.
- `exhausted` is "the interpreter's fuel ran out inside a call" (111-113). `out_of_calls` turns it into `out_of_fuel` only at the outermost level (`EvalIr.antt:520`).
- The tree evaluator uses `stack_overflow` for fuel exhaustion: `eval zero e s = (thrown stack_overflow, s)` (`eval/specs/Eval.antt:349`).
- `lower/proofs/EvalFuel.antt:1-4` proves fuel monotonicity by saying "Every form passes an exception out, so a part that ran out would make the whole run out". `try` makes that sentence false.
- Uncaught errors are rendered by spec functions in `cli/specs/Lib.antt` (`render_uncaught`, line 357; `stderr_report`, 461), outside the evaluator.

**Provenance.**
- `ast::Expr` leaves and heads carry `Span`s (`ast/specs/Lib.antt:30-45`).
- The resolved tree `Res` has none (`lower/specs/Scopes.antt:97-107`).
- `CodeInfo` has only `site : Option ℕ`, the method definition's byte offset (`ir/specs/Lib.antt:80-89`).
- #360 (closed) chose side tables over more spans, for top-level statement lines and scope warnings. Nothing gives a line for an arbitrary statement.

**Lowering theorem.** `lower-refines` (`lower/proofs/Refine.antt`, 5,078 lines) relates lowered code under `eval_ir` to the tree semantics `reval`. It leaves method definitions out: "`Supp` is `⊥` for them" (`lower/README.md`, near line 290). Calls of user functions are therefore not yet in the refinement proof. **This is the window.**

**Planned.** #29 (M10: `throw`, `try/catch/else/finally`, `rethrow`, builtin exception types, uncaught messages, `show`/`print` as generic functions, `IOBuffer`/`stdout`). #346 (fuel monotonicity), #664, #367 (process as an event trace). Tasks and threads are a non-goal (`docs/SPEC.md`, "Not goals").

## 2. The frontier

### 2.1 What Julia does

- **Interpreter.** `src/interpreter.c` handles `EnterNode` with `jl_enter_handler`, `setjmp` and a recursive `eval_body` (about lines 655-750). `leave` longjmps back to the enter (about 750-785). The token stored for `enter` is the exception-stack depth (`jl_excstack_state`), which `pop_exception` restores. Calls recurse natively.
- **Lowering of `finally`.** JuliaLowering duplicates the `finally` block: one copy for the exceptional path, one for normal exits, with a tag variable choosing `return`, `break` or `continue` afterwards (`JuliaLowering/src/linear_ir.jl:529-570`). `code_lowered` on a `try/catch/finally` shows nested `enter`s, `$(Expr(:leave, ...))`, `:the_exception`, `:pop_exception` and the tag slot.
- **`@goto`.** Lowering emits `leave` and `pop_exception` according to the handler stacks at the jump and at the label (`linear_ir.jl`, `compile_body`, about 1175-1190).
- **DebugInfo.** `Core.DebugInfo(def, linetable, edges, codelocs)`; `codelocs` is a compressed triple per statement. With byte-precise info the linetable is a compressed source byte table, which is where columns come from (`JuliaLowering/src/eval.jl:440-520`).
- **JuliaInterpreter.jl** uses `Frame{caller, callee, framecode, framedata, pc, world}`. `FrameData` holds `exception_frames` (catch targets, innermost last), `exception_scopes`, `exceptions` and `last_exception` ([types.jl](https://github.com/JuliaDebug/JuliaInterpreter.jl/blob/master/src/types.jl)). This is the explicit-handler-stack design, in Julia itself.

### 2.2 Observed in 1.14.0-rc1

| Program | Result |
|---|---|
| `try return 1 finally println("fin") end` | `fin`, then `1` |
| `try return 1 finally return 2 end` | `2` |
| `break`/`continue` inside `try ... finally` in a loop | `finally` runs each time |
| `try 1 catch; 2 else 3 finally println("F") end` | `F`; value `3` |
| `@goto` out of `try` that has `finally` | syntax error: "`goto` out of a `try` block is not permitted with `finally`" |
| `@goto` out of a `finally` block, overriding a `return` | allowed |
| error inside `catch` | `current_exceptions()` holds both, each with a backtrace |
| error inside `finally` | stack of 2 |
| `rethrow(new)` in `catch` | replaces the top; length 1 |
| `rethrow()` outside `catch` | `ErrorException("rethrow() not allowed outside a catch block")` |
| Exception stack across tasks | per task |
| Uncaught error inside `catch` | newest error, `in expression starting at`, then `caused by:` with the older one |
| `r(n)` recursion on the default stack | 100,000 deep works; 1,000,000 is `StackOverflowError` |
| Caught stack overflow | also emits "Warning: detected a stack overflow; program state may be corrupted..." |
| Uncaught stack overflow | header `StackOverflowError:`, then `... repeated 79984 times`; the count comes from the 80,000-entry backtrace buffer (`src/julia_threads.h:129`) |

An uncaught error from a script looks like this:

```
ERROR: LoadError: boom 2
Stacktrace:
 [1] error(s::String)
   @ Base error.jl:56
 [2] g(x::Int64)
   @ Main /path/a.jl:3:5
 [3] f(x::Int64)
   @ Main /path/a.jl:5:8
 [4] top-level scope
   @ /path/a.jl:7:1
in expression starting at /path/a.jl:7
```

Stack traces carry columns, and frames from Base's own source files.

### 2.3 Tasks and printing

This is the least obvious finding.

- `println` goes `print(io, xs...)` → `lock(io)` / `try` / `finally unlock(io)` (`base/strings/io.jl:32-58`) → `unsafe_write(::LibuvStream)` → `uv_write` → `wait()` (`base/stream.jl:1077-1103, 1155-1173`).
- **Writes yield, depending on what stdout is.** `schedule(@task ran[] = true); println("x"); Core.println(ran[])` prints `true` when stdout or stderr is a pipe or a pty, and `false` when redirected to a file.
- In one piped run another task's line landed between `println`'s text and its newline (`hiT2 ran`).
- So the reference's output order is not a function of the program alone.
- A program waiting on a `Condition` that nothing notifies hung until killed **[inferred from a 30 s timeout]**.

So the non-goal "tasks and threads" is compatible with M10, but not with loading upstream Base unchanged. The first upstream `println` needs `current_task()` (`base/lock.jl`, `ReentrantLock`), `try/finally`, and `wait()` behind the write. With exactly one task, all three are trivial: the lock is uncontended and the run queue is empty. #103 also lists `Task` among the runtime objects, and `channels`/`task`/`libuv` in the load order.

### 2.4 Literature

- **Evaluator to machine.** Ager, Biernacki, Danvy, Midtgaard (PPDP 2003): CPS transformation then defunctionalisation turns a definitional interpreter into an abstract machine **[memory]**. The continuation stack is the defunctionalised context. Verne's `eval_ir` is already half way: `step` is small, and only calls still recurse.
- **AAM** (Van Horn and Might, ICFP 2010): store-allocate continuations to make any such machine finitely abstractable **[memory]**. Relevant later for proofs about Julia programs, not now.
- **Clocked semantics** (Owens, Myreen, Kumar, Tan, *Functional Big-Step Semantics*, ESOP 2016): one clock threaded through a functional evaluator; used in CakeML. In that style a timeout is a separate abort result that language-level handlers cannot catch **[memory]**. This is the standard answer to risk 1.
- **Big-step to small-step** can be derived mechanically via CPS and defunctionalisation, including exceptions ([Springer chapter](https://link.springer.com/chapter/10.1007/978-3-030-17184-1_8), search summary only).
- **Effect handlers.** Plotkin and Pretnar (ESOP 2009); Koka (Leijen, POPL 2017) **[memory]**. OCaml 5 (Sivaramakrishnan et al., PLDI 2021) gives a CEK-style semantics over stacks of fibers, with one-shot continuations, `discontinue` to run cleanup, and backtraces kept well formed. WasmFX (*Continuing WebAssembly with Effect Handlers*, OOPSLA 2023) types the same thing for a low-level target **[memory]**.
- **Consequence for Verne [inferred].** A Julia task is a one-shot coroutine: a saved frame stack. With explicit frames, `yieldto` is a swap of two lists. No effect system is needed.
- **Open.** I found no formal semantics of Julia's exceptions or tasks, and no mechanised account of `finally` against a defunctionalised stack in this setting. The search was short, so this is weak evidence. The Julia manual documents no rule for when I/O yields.

## 3. Far-out risks, ranked

### R1. `catch` swallows fuel exhaustion and "unsupported". Bites at M10. Confidence: high.

- `try f() catch; 0 end` around a run that exhausts fuel returns `0`. More fuel returns something else.
- That falsifies fuel monotonicity (#346), and with it SPEC's "for some fuel `specs.eval` returns the same outcome".
- A catch-all around an unsupported builtin continues with behaviour Julia doesn't have. `conformance` requires a clear "not supported" failure.
- In the tree evaluator, fuel exhaustion *is* `stack_overflow`, which Julia programs can legitimately catch.
- **Decision now:** split `Outcome` into a catchable `thrown` and an uncatchable `aborted (out_of_fuel | unsupported)`.
- **Cost:** now, a mechanical change across `base`, `eval`, `reval`, `EvalFuel` and `Refine`. Later, the same change plus every handler case written since.

### R2. Exceptions are a closed spec enum, but Julia throws any value. Bites at M10. Confidence: high.

- `throw(42)` and `throw(MyError(...))` are legal, and `catch e` binds a `Value`. `thrown : Exception` can express neither.
- Internal errors (`divide_error`, `method_error` ...) must become values with `typeof(e) == DivideError`, fields (`e.args`, `e.var`) and `===`.
- Proofs match on `Exception` constructors throughout.
- **Choice:** (a) `thrown : Value`, with builtin exceptions as struct instances of seeded types (#740 gives structs); or (b) keep the enum, add `raised Value`, and define a total `reify : Exception → Value` used only at `catch`.
- **[inferred]** (b) is far cheaper now and disturbs no proof. (a) is what upstream Base needs, since `boot.jl` defines about 25 exception types (#103). (b) can migrate to (a) if `reify` is the only reader.
- Also: **printing an uncaught error runs user code.** `Base.showerror(io, e::MyError)` is an ordinary method. `render_uncaught` in `cli/specs` cannot call it, so error rendering must move into the evaluator or prelude at M10/M11. Decide before #313 proves the binary performs "exactly the default binding's effects".

### R3. Native recursion, retrofitted after calls, handlers and hooks depend on it. Bites at M10, M11 and M12. Confidence: high that it should change; medium on the cost figures.

- `try` inside recursion, `current_exceptions`, backtraces and tasks all need the stack as data. `runner` hides it.
- `eval`'s Rattle stack sits outside every theorem. A 1 GiB thread is not portable (#101: wasm and embedded targets cannot assume it) **[inferred]**.
- Every Rattle builtin that calls back into Julia (a future `show`, `==`, `iterate` or `convert` hook) recurses natively and can never be suspended. **Make it a rule that builtins are leaves**: callbacks are prelude Julia or `Control` requests. `rf.run_builtin` is the single seam today (#740).
- **Cost now:** `Control` gains call and return; `runner`, `runner-pos` and `callee-runs` go away; `proofs/Calls.antt` (196 lines) is rewritten; `Walk.antt` is restated over the new run. Builtin-only statements are unchanged, so most of `Refine.antt` should survive if `step` stays frame-local. **This is unverified; the spike in P1 measures it.**
- **Cost later:** the same, plus a proof of calls built on `runner`, plus handler cases stated twice.

### R4. No statement-level provenance. Bites at M10 for traces; errors are far from their cause. Confidence: high.

- `Res` drops spans, so `cmp` cannot emit them.
- Retrofitting means adding a position to `Res`, `Core`, `lw.Build`, `Linear`'s items, `renumber` and `CodeInfo`, plus every `Res` pattern match in `Refine.antt` **[inferred]**.
- A side table avoids most of that. `CodeInfo.lines : List ℕ` runs parallel to `code`, and `Linear` items carry it. The semantics never reads it except to build a trace.
- The problem is feeding it: scope resolution must preserve order or keys, so that `cmp` knows which source node it is compiling. `#360` chose a numbering side table for assignments. That does not extend to all statements once desugaring duplicates subtrees (`finally`, `for` specs) **[inferred]**.
- So one position marker node in the desugared and resolved trees (as `LineNumberNode` is in `Expr`) is likely the cheapest. It is transparent to the semantics, with one lemma saying so.

### R5. Stack-trace conformance is unbounded unless it is scoped now. Bites at M10/M11. Confidence: high.

- Reference traces contain Base file and line numbers, `[inlined]` markers, `repeated N times` counts that depend on its native stack, `var"#1#2"` names, home-directory contraction and columns.
- Verne cannot match Base frames with its own prelude.
- **Decide:** conformance compares the error line and `in expression starting at`, plus *user* frames (name, signature, file:line:column). Base frames, inlining markers and repeat counts are normalised away. Record it as a stated difference.
- Trace content must be captured at `throw` time, since `catch_backtrace` outlives the frames. Put it in the machine's exception stack, not in `Exception`, so that lowering's `Refines` doesn't have to compare positions.

### R6. Per-task state gets scattered. Bites at upstream Base and any Task support. Confidence: medium.

- The exception stack, handler stack, frames, world age, `ScopedValue` scope (`EnterNode`'s `scope` operand) and later the RNG are per task.
- If they become fields of `Process` or `Machine` beside globals and trace, adding tasks splits records in every proof.
- Group them into a `Task` record now: `Machine {task : Task, process}`. It is cheap now.

### R7. "Writes are synchronous" is baked into the process model. Bites only with tasks. Confidence: high on the observation, medium on relevance.

- `Event` `write` never blocks. A pipe or TTY in Julia yields.
- A task-capable spec must pick: writes yield (matching the pipe that conformance captures through, I assume, **unverified**), or writes don't (matching file redirection).
- Cheap to leave open if `write` stays a request the machine handles, not a direct append inside a builtin. Today `invoke` appends inside `run_builtin`.

### R8. Lowered `finally` is duplicated code. Bites at M10's refinement proof. Confidence: medium.

- Matching Julia means `cmp` compiles the `finally` subtree twice, with a tag slot, and `method` definitions or labels inside it must not be duplicated naively.
- The simulation needs `NodeSim` applied at two code positions. The current per-node induction supports that **[inferred]**. Termination measures and `Room`/`count` bounds in `Refine.antt` double with nesting, so size premises must allow `2^depth`.
- Alternative: a `finally` with one copy and a saved continuation in the machine. It is simpler to prove but departs from the `CodeInfo` shape SPEC wants for a later JIT.

### Smaller ones

- **`InterruptException`** is asynchronous. It belongs in the environment as an input event (#367), checked between steps. With an explicit stack this is one test per step. Julia scripts exit on Ctrl-C by default **[memory]**.
- **`StackOverflowError`**: keep a stated depth. 100,000 is inside what Julia reaches on an 8 MB stack. A `catch` of it must unwind normally. Memory grows with depth, so the limit also bounds the heap.
- **Deadlock**: a Verne scheduler with an empty run queue and a blocked main task must end with a stated outcome. Julia hangs.

## 4. Proposals

### P1. `eval_ir` as a machine with an explicit stack, one budget, before M10

**Problem.** R3, #664, and M10's need for handlers (R1, R8).

**Proposal.**

```
Activation = { code, pc, frame, world, result_stmt, handlers : List Handler }
Handler    = { catch_pc, exc_depth }
Task       = { stack : List Activation,          -- head runs
               excs  : List (Value, Trace) }     -- current_exceptions
Machine    = { task : Task, process : Process }
Control    = next | jump l | returned v | call body args | enter l | leave n | pop_exception k
step : Machine → Step
run  : ℕ → Machine → Result × Machine            -- one unit of fuel per step
```

- Keep statement execution frame-local, as `step_with` is now, returning `Control`. The outer `run` alone pushes and pops activations.
- **Throw:** take the innermost handler of the top activation; if there is none, pop the activation and repeat. Each pop costs no fuel and is structural on the stack.
- **`StackOverflowError`:** `call` when `length stack = depth`.
- **Uncatchable aborts** (from P2) bypass handlers.

**What it buys.**
- #664 closes by construction.
- #346 for `eval_ir` becomes a short induction over iteration of `step`.
- No native-stack assumption for calls.
- Traces are a `map` over the stack.
- Tasks become a list of `Task`s.

**Alternatives.**
- Keep recursion and return a `thrown` result through `runner`, handling `try` per frame. This works for M10 exceptions and is the smallest change. It gives no tasks, traces need a shadow stack, and depth stays tied to the native stack.
- Full CEK over `Expr`: rejected, since IR is already the form Julia and a future JIT use.
- A recursive big-step spec proved equivalent to the machine: not needed, since `reval` already plays that role.

**Cost now.** `EvalIr.antt` (547 lines) partly, `eval_ir.rt` (1,022 lines) partly, `Calls.antt` rewritten, `Walk.antt` and `Invariants.antt` adjusted, plus whatever `Refine.antt` needs (unknown).

**Saves later.** Doing calls in the lowering theorem once, not twice. That proof needs a stack-generic lemma ("running a body above any stack `k` returns to `k`"), which should be designed with the machine.

**First step (one session).** Restate `walk` and `run_from-walk` over a `Machine` with a stack, with `Control.call` added and no handlers. Re-check the builtin-only simulation lemmas against it in a scratch copy. Measure: lines of `Refine.antt`, `Calls.antt` and `Walk.antt` that fail, and check time before and after.

**Questions.** Is depth 100,000 still the stated limit? Should the tree evaluator `eval` stay recursive? I suggest yes: it is an M4 reference, not the machine.

### P2. Three kinds of outcome, and Julia values as exceptions

**Problem.** R1 and R2.

**Proposal.**

```
Outcome = ok Value | thrown Exception | aborted Abort
Abort   = out_of_fuel | unsupported
Exception gains: raised Value
reify : Defs → Exception → Value        -- total; the only reader at `catch`
```

- `catch`, `finally`, `current_exceptions` see only `thrown`. `aborted` runs no `finally`.
- The tree evaluator's `eval zero` returns `aborted out_of_fuel`. `stack_overflow` then means only Julia's depth limit.
- `EvalFuel`'s argument becomes "every form passes an abort out", which stays true under `try`.
- Uncaught rendering becomes a prelude or evaluator step that calls `showerror`. Built-in renderings stay as they are until M11.

**Alternatives.** A flag on `Exception` (`catchable e`): smaller, but every handler must remember it, and a proof cannot force it. `thrown : Value` now: cleanest, but it touches every builtin contract and waits on seeded exception types.

**Cost now.** A mechanical sweep, best done before M10's first layer. **Saves later.** Re-proving monotonicity with handlers in place, and a class of silent wrong behaviour in difftests.

**First step.** A planted-bug spike: add a toy `try_catch` node to `reval` and state `mono` for it, both ways. It should fail with today's `Outcome` and go through with `aborted`.

**Questions.** Is `aborted` also right for internal "can't happen" `unsupported`s (statement past the code)? Should the CLI give aborts a distinct exit status?

### P3. Provenance, traces and the task boundary, decided before M10

**Problem.** R4 to R7.

**Proposal.**
1. A transparent `at Span Res` marker (or equivalent) from desugaring to `cmp`, emitted into `CodeInfo.lines`, parallel to `code`. One well-formedness claim (same length) and one lemma (the semantics ignores it).
2. A trace is captured at `throw`: for each activation, method name, signature, file, line, column.
3. A written conformance rule for traces (R5).
4. Tasks: keep them a non-goal, but record the *shape* now.
   - Per-task state lives in `Task`.
   - Builtins are leaves.
   - `write` is a machine-level request.
   - The later scheduler is deterministic, single-threaded and FIFO. It switches only at `yield`, `wait`, `schedule`+`wait`, channel operations and (by a stated rule) stream writes.
   - Its spec: `step` over `{current, runq, blocked}`, with an empty `runq` and a blocked main task an outcome `aborted deadlock`.
   - Its claim: the trace is a function of the program and the environment. That is *one* of Julia's permitted schedules, so it is a tested claim against Julia, not a proved one.
5. Until then, `@async`, `Task`, `Channel` report "not supported".

**Alternatives.** Byte offsets per statement without a tree marker (needs a parallel numbering that survives desugaring). A nondeterministic relational scheduler (faithful, but it breaks the functional-spec style, and difftests could not use it).

**Cost now.** The marker touches `Desugar`, `Scopes`, `Lower`, `Linear` and the `Res` matches in the lowering proofs. It is cheaper before `try`, closures and modules add constructors. **Saves later.** A second pass over every one of those constructors.

**First step.** Add `at` around assignments and calls only, and prove `reval (at p r) = reval r`. Measure how many proofs in `lower/proofs` break.

**Questions.** Must columns match, or lines only? Is loading upstream `print`/`lock` in scope before any task support? (With one task it can be, given `current_task` as a constant object and `wait` on a write as a no-op.)

### Suggested order

P2 first (small, and everything else depends on it), then P1, then P3's marker, then M10.

## Not verified

- How much of `Refine.antt` survives P1. Nothing was built.
- Whether the conformance script captures through a pipe (assumed in R7).
- Julia's trace shape under `--compile=min` or different inlining settings.
- TTY behaviour was checked through `script`, not a real terminal.
- The task-switch experiments are a few single-threaded runs, not a guarantee of Julia's scheduling.
- Literature marked **[memory]** was not reopened. I read parts of the OCaml paper only.
- Line numbers in `src/interpreter.c` and `linear_ir.jl` are approximate where marked "about".

## Sources

- Verne: `docs/SPEC.md`; `eval/README.md`; `eval/specs/{EvalIr,Eval}.antt`; `eval/lemmas/Walk.antt`; `base/specs/Lib.antt`; `lower/README.md`; `lower/proofs/{Refine,EvalFuel}.antt`; `lower/specs/Scopes.antt`; `ir/specs/Lib.antt`; `ast/specs/Lib.antt`; `cli/specs/Lib.antt`; issues #29, #102, #103, #344, #346, #360, #367, #663, #664, #740.
- Julia 1.14: `src/interpreter.c`, `src/julia_threads.h`, `JuliaLowering/src/{linear_ir,eval}.jl`, `base/{stream,task,lock,coreio,errorshow,client,boot}.jl`, `base/strings/io.jl`.
- JuliaInterpreter.jl: https://github.com/JuliaDebug/JuliaInterpreter.jl/blob/master/src/types.jl
- Sivaramakrishnan et al., *Retrofitting Effect Handlers onto OCaml*, PLDI 2021: https://arxiv.org/abs/2104.00250
- Owens et al., *Functional Big-Step Semantics*, ESOP 2016: https://doi.org/10.1007/978-3-662-49498-1_23
- Big-step to small-step transformation: https://link.springer.com/chapter/10.1007/978-3-030-17184-1_8
- Ager et al., *A functional correspondence between evaluators and abstract machines*, PPDP 2003: https://doi.org/10.1145/888251.888254 **[memory]**
- Van Horn and Might, *Abstracting Abstract Machines*, ICFP 2010: https://doi.org/10.1145/1863543.1863553 **[memory]**
- *Continuing WebAssembly with Effect Handlers*, OOPSLA 2023: https://arxiv.org/abs/2308.08347 **[memory]**
