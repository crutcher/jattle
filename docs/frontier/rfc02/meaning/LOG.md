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

## What is proved or measured, and where

## Decisions, with reasons

## What failed, and why

## Next step
