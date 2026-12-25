# Log of `meaning`

## Forecast (written 2026-12-25 11:30 UTC, after reading the specs and lemma statements, before any proof or run; left as it is)

**Shape.** The tree of a file is built from S10's tree of one thunk, statement after statement, with `>>=`; lowering, warnings and the report are pure functions in between.
Then `session`'s effects are a look at the image of that tree under `effect_of`. The recursion comes free, by `Agree.antt`.

| Part | Lines of AnTT | What I expect |
|---|---|---|
| The two roots `eval_ir` and `eval_ir_in` from any process, both evaluators | 80 | works; `s_go-seen` wants an empty trace at the start, `Trace.antt` gives it |
| One statement, then a file: tree, and a run as a look at it | 200 | works, by induction on the list of statements |
| The converse: what the tree shows to its end, some limits reach | 150 | works; one fuel and one depth for all statements (the largest), so it needs "more changes nothing" in both |
| `session`: bytes, report, exit status, syntax errors, too large | 150 | works; the hurdle is that `cli` shuts `interpret` and that the lemmas about it are in `proofs/`, which a lemma file can't use |
| Endings as a type; today's `Ended` can't be honest, as a theorem | 100 | the type is easy; two different runs with one `Ended` show that it lies |
| RFC 12: honest, monotone, fit | 60, 150, 60 | honest is nearly in `Laws.antt`; monotone needs the real limits as one test on states; fit becomes a bound on callers |
| The two trees tied | 250 | they show the same; P7's needs output nodes first, and the red team's missing link to `move` |
| Trees or data | 3 ways, 3 facts each | sum loop 90 (data), 100 (S10's tree), 110 (P7's). Nested call 60, 70, 40. Recursion 80, 90, 60. No ratio near 3 |

**Likeliest obstacle:** the tree itself might end in a limit. `out_of_calls` turns a builtin's own `exhausted` into "out of fuel", so "the tree knows no limit" needs a walk over
all builtins (none throws `exhausted` or `stack_overflow`): 150 to 250 lines. Second: checking time, since `lower` and `cli` are big and four build slots are shared by six sessions.

**Kill test:** I expect no change to `move` or to the binary's root for the headline. I do expect one for honest endings: `ended_of` in `lower/specs/Run.antt` writes `uncaught` for a limit.

**Verdict I expect (70%):** a step on plain data is the definition; the tree is grown from it, for the three things that data can't say (an endless run as one object, one body alone, two engines with other silent steps).

## Where it stands

11:35 UTC. The generic part is proved in a mock project (nothing of Verne in it yet): looks at trees, and a `Phase`, which is a part of a run with its tree and four laws.
Builds wait for the quiet period to end.

## The root path, in ten lines (read)

1. `verne FILE` is `main.rt`'s loop `perform` over `session::step`. The loop has no contract (`#[unconfined]`); `step`'s is: what a stage has left to do is what it gives now, then what the next has left (`ss.left_of`).
2. So all effects together are `ss.session`, and for a readable file `ss.ran`: the events' effects, then the report on stderr, then the exit status.
3. The parse comes first, whole, under the limit `parse_depth`. With a syntax error, the statements before it still run, and then the error is the end.
4. What is left of a program is `rn.whole_of`; at the start that is `rn.run_program_at fuel x`: the children of the top node in turn, each one's parts (`a; b`) in turn, from process `start`.
5. **One statement** (`run_one`): lower it with the globals and method bodies that the process has now. A lowering error ends the file, and the process is as it was.
6. Else: Main's naming state moves on; the warnings are written as log events; the statement's own method bodies join the program's.
7. Its code runs from a new frame in that process (`run_code`): by `eval_ir` until the program has defined something, and by `eval_ir_in`, which dispatches, from then on. Both roots give the same (`run_code-closed`).
8. A value: the next statement runs in the process that is left (globals, heap, types, methods, trace). The value itself is dropped, but for the last.
9. An exception: `reported` makes it what Verne prints, `uncaught` joins the trace, the file ends. **The limit on calls takes this way too.** Out of fuel: the file ends with `ran_out`, and nothing joins the trace.
10. Each statement has the whole fuel, 2^62, for each activation. The trace only grows; a host may take it out at any pause (`take_trace`).

## What is proved or measured, and where

| What | How sure | Where |
|---|---|---|
| Four programs (ends, throws, endless, cut by a limit): both evaluators write the same bytes, and what the statement says of them | ran, on the binary of `972d148d` | below |
| The limit on calls is reported as Julia's: `ERROR: LoadError: StackOverflowError:`, exit 1 | ran | `f(n) = f(n + 1) + 1; f(0)` |
| **The parser's limit is reported as a syntax error, on a file that Julia runs:** 16,000 nested parentheses give `ParseError` and exit 1; Julia prints the value, exit 0 (its own parser overflows, warns, and falls back). With 9,000 both print it | ran | `x = ((…1…))` |
| **By default an endless loop prints nothing:** `while true; println(1); end` writes nothing on the recursion, which gives a statement's effects at its end. `--machine` prints at once | ran, one second each | the contract of `session::step` allows both |

## Decisions, with reasons

## What failed, and why

## Next step
