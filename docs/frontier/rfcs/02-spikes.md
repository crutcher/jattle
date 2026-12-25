# RFC 02: briefs for the first three spikes

Part of #921. 2026-12-25. Each section below is a whole brief for one session. To start one: *"Run spike A1 from
`docs/frontier/rfcs/02-spikes.md` on `claude/rfc02-planning-463743`."* **A1** asks whether the
machine is fast enough to be the default, **A2** where a collection goes and what it costs, **B1** whether
handlers work in the real evaluators.

**When:** A1 needs a quiet machine. B1 needs none, so it can start at any time. A2 can be written at any time, but
its timings need a quiet machine too. A2 and B1 both change `eval_ir.rt`, each on its own branch.

Words: the *recursion* is `eval_ir`, the default evaluator. The *machine* is `s_eval_ir`, run by
`verne --machine FILE`; its waiting callers are data.

---

## A1. Is the machine fast enough to be the default?

You time Verne's two evaluators against each other. Timings only: no change in `crates/`.

**Why.** We plan to make the machine the default when streaming lands (#1642, #1662, #1667), because only it
shows output as it happens. The case against is speed, and the evidence disagrees. #1602 saw the machine about
10% slower on `fib(24)`, on a noisy machine. RFC 02's first half timed `fib(25)` at 1.17 s and 1.16 s, but that
was an older machine, with one budget for the whole run.

**Start from**
- `crutcher/a469d9/stream-3` at `b33144ae`: both evaluators, with streaming. This is the comparison.
- `main` at `59866b01`: the same without streaming, to see what streaming itself costs.
- The harness: `git show rfc/02:docs/frontier/reviews/02/timing/timing.sh`. It interleaves the runs and pins
  them to a core.

Work on `spike/rfc02-a1`, from `b33144ae`. Build `//crates/verne/cli/verne` at both commits, and copy each
binary out of `bazel-bin` before the next build. Time the **shipped, proved** binary: a proved one and an
unproved one are compiled differently, and differed by about 10%.

**Files, all new:** `docs/frontier/reviews/02/a1/`, with the programs, the script, the raw runs and a README that
has the table and the verdict.

**Programs.** The `cli` profile gives each activation 10^6 moves, so a long loop must be split into calls.

| Program | What it shows | Forecast, machine / recursion |
|---|---|---|
| `fib(27)` | calls | 1.00–1.10 |
| 500 calls of a loop of 20,000 additions | plain statements | 0.97–1.05 |
| `d(n) = n == 0 ? 0 : 1 + d(n - 1)`, at 90,000 | deep calls | 0.70–0.95, and about a quarter of the memory |
| 100 calls that each run `println` 1,000 times, to a file | a pause at each event | 1.00–1.15 |
| every program in `tests/conformance/run`, in one sum | start-up, and everything small | 0.98–1.03 |
| a `main()` that prints a line, then works for about 2 s | the time to the first byte | not a ratio: under 50 ms against about 2 s |

Streaming's own cost, the recursion at `b33144ae` over `main`: 1.00–1.03.

**Method**
- Check `uptime` before and after. A load above 4 at either end spoils the batch: throw it away and run it later.
- At least 15 runs each, interleaved. Give the median, the minimum and the middle half's range of the **user**
  time, and the peak memory.
- Run the recursion twice under two names. How far those two differ is the noise, and no smaller difference counts.
- Check that both evaluators print the same.

**What would change our answer.** Fixed now, before any number:

| Result, in median user time | Then |
|---|---|
| every program at most 1.15, and their geometric mean at most 1.10 | the machine becomes the default with streaming |
| any program above 1.50, or a mean above 1.25 | it waits until it collects inside calls, which is the older plan |
| anything between | the machine still becomes the default, and the slow case gets a named follow-up |

**Stop** when the table is full; or after two spoiled batches, with what you have; or if a build fails for a reason
of its own. Don't make anything faster.

**Limits.** Build through the machine's build slots, in the background, with `nice -n 19`. No pull request, no
issue, and no comment: #1667 asks crutcher about the default, and we don't answer there. Commits start with
`spike:` and have no attribution lines. Push with plain `git push`. End with the verdict and the numbers beside
the forecast.

---

## A2. Where does a collection go, and what does it cost?

You write a rough, **unproved** collector over Verne's heap, run it inside calls on the machine, and measure it.

**Why.** Verne never frees a mutable object. By our research page, a function that makes a million of them and
drops each ends at 198 MB. The page
(`git show origin/claude/rfc02-roots-54b5ea:docs/frontier/rfcs/02-roots.md`) collects at the head of `s_run`'s
loop. With streaming, the binary runs another loop, `s_listen`. Both call `move_one`, so our answer is now: **at
the head of `move_one`**. Nothing has tested it.

**Start from** `crutcher/a469d9/stream-3` at `b33144ae`, on `spike/rfc02-a2`.

**What to build**
1. **A store.** Today `Process.heap` is a `Vec<Cell>`, and a handle is a position in it. A collector that only
   empties cells still leaves one entry an object, so the heap would still grow. The simplest shape that doesn't:
   the live cells in the order they were made, their handles in a second vector (sorted, since handles only
   grow), and the next handle. Look up by binary search. Never reuse a handle. RFC 03 has a better one for later.
2. **Mark and compact,** with a worklist and not recursion. Roots: the globals' values, and the slots and
   statement values of the running frame and of each `Suspended`. Follow tuples, immutable instances and cells.
3. **The trigger,** at the head of `move_one`: never, on growth, or before every move. On growth means that the
   store has doubled since the last collection and passed some smallest size.
4. **A read of a missing cell** ends the run with a message of its own, so that a lost object can't pass for
   another error.

**Files:** `eval/src/process.rt` (`Cell`, `Process`), `eval/src/eval_ir.rt` (`new_cell`, `move_one`),
`eval/src/reflect.rt` (`cell_field`, `getprop`, `setprop`, `materialize`, `call_process`), and a binary with
`proved = False` whose name ends in `_unproved`, as in `rfc/02`'s `docs/frontier/reviews/02/verne_big`. Results
go in `docs/frontier/reviews/02/a2/`. Forecast: 250–350 lines of code.

**Measure,** with `--machine`, against the same unproved binary with the trigger on "never":

| What | Forecast |
|---|---|
| 1,000 calls that each make 1,000 objects and drop them: peak memory | under 5 MB, from about 200 MB |
| the same: time | 0.95–1.05 |
| `fib(27)` and a plain loop, which make no objects: time | at most 1.02 |
| 90,000 callers waiting, and the innermost makes a million objects | bad if the trigger ignores the callers: each collection walks them all. Then count the frames in the trigger, and measure again |
| a list of 100,000 live objects, growing | at most 1.3 |
| `tests/conformance/run`, collecting before every move | the same output from every program |

Write a few programs for the last line, since few of today's hold a mutable object: the only handle in a waiting
caller's slot, in a caller's statement value, in a global, inside a tuple in an instance, in another cell, and
in a cycle. **Then leave the callers' frames out of the roots:** one of these programs must fail. If none does, the test
proves nothing.

**What would change our plan**
- **A cell is lost although all the roots above are marked:** some value lives outside `State` and the globals.
  Write down where. The roots proof (spike A3) then has to say more.
- **The trigger costs more than 5% where nothing is allocated:** it moves to calls and backward jumps.
- **Memory doesn't fall:** find out what keeps it. The plan to collect only on the machine rests on this number.

One thing to confirm: on the machine, the first move of a statement comes after the previous statement's end. So
a safe point between statements may be needed only for the recursion.

**Stop** when the table is full; or past 500 lines; or if an unproved build still wants the specs changed in more
than a few places. In that case write down what it asked for, since the real change will meet it too.

**Limits.** Timings need a load under 4; the rest doesn't. Don't prove anything, and don't collect on the
recursion. Build through the machine's build slots, in the background, with `nice -n 19`. No pull request, issue
or comment. Commits start with `spike:` and have no attribution lines. Push with plain `git push`. End with a
verdict (keep, change or drop), the numbers beside the forecast, and what would clash with B1, which changes
`eval_ir.rt` too.

---

## B1. Do handlers work in the real evaluators?

You put `try` and `catch` into both of Verne's evaluators, **unproved**, and run them on hand-written code.
Lowering `try` from Julia's syntax is not part of this.

**Why.** A small proved model says that both evaluators can catch and still agree. Read its page first:
`git show origin/claude/rfc02-handlers-cbc824:docs/frontier/rfcs/02-handlers.md`. Its values are numbers and it
has only a few statements. We want to know what the real `eval_ir.rt` adds before anyone proves it.

**Start from** `crutcher/a469d9/stream-3` at `b33144ae`, on `spike/rfc02-b1`.

**What to build**
1. **Four statements** in `ir`'s `Stmt`: `enter` with its catch block, `leave` with the `enter`s it closes,
   `pop_exception`, and `the_exception`.
2. **`Handler { target, world }`,** and a list of them in `Frame`. The exceptions being handled go in `Process`.
3. **`catch_in`,** the only place that asks whether an exception may be caught. `Exhausted`, `Unsupported` and
   `StackOverflowError` never are.
4. **The recursion:** `run_from` asks `catch_in` when a step fails, and goes on at the catch block.
5. **The machine:** each place in `move_one` that ends the run with `Thrown` goes through one function, which
   tries the running activation and then pops callers until one catches. A caught throw costs the one move that
   threw, and popping costs none.
6. **`rethrow`,** as a builtin that takes the top exception off and throws it.

**A gap to expect.** In Julia, `e` in `catch e` is an ordinary object. In Verne an `Exception` isn't a `Value`, so
`the_exception` has nothing right to give. Give a placeholder, and list every place where the choice matters. A
later spike decides it.

**Files:** `ir/src/lib.rt`, `eval/src/eval_ir.rt`, `eval/src/process.rt`, every place that builds a `Frame` or a
`Process`, and a driver with `proved = False` whose name ends in `_unproved`. It builds each case's code by hand
(`eval/src/eval_ir_tests.rt` shows how), runs it on both evaluators, and prints. Results go in
`docs/frontier/reviews/02/b1/`. Forecast: 200–300 lines in `crates/`, 250–400 in the driver.

**Cases.** The Julia programs and rc1's output are on the model's branch, in `docs/frontier/reviews/02-handlers/julia`.
Copy each program's statements from rc1's `code_lowered`.

| Case | Both evaluators must give |
|---|---|
| `deep`, `finally`, `store` | rc1's stdout |
| `leave_two` | nothing on stdout, then an uncaught `DivideError` |
| `world` | rc1's stdout, but `println(1)` in place of `typeof(e)` |
| `caused_by` | `5`, then an uncaught `UndefVarError`, with the `DivideError` still in `Process`. The text "caused by" is for later |
| `rethrow` | an uncaught `DivideError`, with nothing left in `Process` |
| endless recursion inside a `try`, out of fuel inside a `try`, `Unsupported` inside a `try` | not caught, on either. Here we differ from Julia on purpose |
| a loop that throws and catches for ever | it ends out of fuel |

Compare the whole process on the two evaluators, not only the output. Also run `tests/conformance/run` on both:
nothing may change.

**Measure**
- **The recursion's stack for each call.** `limits` allows 4 KB and it was measured at about 2.3 KB. Handlers make
  `Frame` bigger. Forecast: under 2.6 KB. Over 4 KB would break the bound that `limits` proves.
- `fib(27)` against the same unproved binary without the change. Forecast: at most 1.03 on both evaluators.

**What would change our plan**
- **The two evaluators differ on a case, and one shared `catch_in` can't repair it:** the page's main claim is wrong.
- **A throw that can't reach the common function:** list it. The agreement proof needs all of them to.
- **The stack for each call passes 4 KB, or `fib` slows by more than 5%:** keep the handlers out of `Frame`, for
  example only in activations that open one.

**Also write down,** for the proofs that come next: each function whose contract would change, and what each of
`Agree.antt`, `Machine.antt` and `Trace.antt` would have to say about it.

**Stop** when every case is right or explained; or past 800 lines in all; or if an unproved build still wants the
specs changed in more than a few places. In that case write down what it asked for.

**Limits.** Don't prove anything, and don't touch lowering. Build through the machine's build slots, in the
background, with `nice -n 19`. No pull request, issue or comment. Commits start with `spike:` and have no
attribution lines. Push with plain `git push`. End with a verdict (keep, change or drop), the numbers beside the
forecast, and what would clash with A2, which changes `eval_ir.rt` too.
