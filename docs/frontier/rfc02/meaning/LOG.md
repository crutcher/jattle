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

14:02 UTC. **Everything in this table is proved, with no open lemma,** and Bazel accepts it (commit `cac74e6d`): `bazel build //crates/verne/eval //crates/verne/lower //crates/verne/cli //crates/verne/cli/verne`.
The verdict on trees or data is written: [TREES-OR-DATA.md](TREES-OR-DATA.md). Two tools that made the pace possible are in [tools/](tools/). The red team is done, and what it found is repaired or written down below.

| File | What it says |
|---|---|
| `eval/lemmas/Looks.antt`, `Phase.antt` | looks at a tree; a part of a run with its tree and four laws (blind, sound, full, grows), and one part after another |
| `eval/lemmas/Throws.antt` | what no builtin throws: a limit, or a program's own value. So the tree evaluator never throws a program's own value (`never-throws`) |
| `eval/lemmas/Fair.antt` | no statement and no delivery ends in a limit by itself |
| `eval/lemmas/Code.antt` | a statement's code is such a part, for every limit; the recursion is the machine at every limit (`rec-same`) |
| `lower/lemmas/File.antt` | a whole file is one (`file`), and `run_program_at` is its run, told with today's words (`file-today`) |
| `cli/proofs/Means.antt` | **the headline** (`session-means`): what `session` does is a finite look at the file's tree, then the last words. Both directions (`ours-right`); an engine that always gives up fails (`gives_up-wrong`) |
| `eval/lemmas/Hosts.antt`, `Limits.antt`, `Fit.antt` | RFC 12 for any code, and for any limit that a host asks about between two moves: honest and monotone, once on plain data (`on-the-way`, `goes-on`) and once on the tree (`honest`, `monotone`); today's two limits are such a host (`today`); never more than `lim` callers wait (`fit`) |
| `cli/proofs/Endings.antt` | RFC 01: the endings of a file as a type; it names the fuel or the limit on calls exactly where one of them stopped the run (`how-honest`), and larger limits change no answer (`how-grows`) |
| `eval/lemmas/Bodies.antt` | **the two trees are one** (`tied`): the machine's tree is the bodies' trees, their calls as nodes, put together. An equation between trees. `call-is`: a call means what the callee means alone, then its caller. `node-is`: the same, seen from the caller's own tree |
| `eval/lemmas/StandIn.antt` | at any one call, a tree that shows what the callee's body shows, as far as a caller can see, may run in its place, and no difference can be seen, either way round (`stand-in`, `other-engine`). What that needs can be proved over plain data (`swap`); two such bodies, as Verne lowers them (`short-for-long`) |
| `eval/lemmas/Respects.antt` | **bodies that mean the same make programs that mean the same** (`respects`, `programs`): P7's `tie_respects`, now for the machine's own trees. Open bodies are compared by their events and their calls, and not by what the callees do |
| `eval/lemmas/Callees.antt` | what a call depends on: the process, the world, and nothing else of its caller's (`asks-is`) |
| `eval/lemmas/Tables.antt` | one program run with two tables of bodies, the program's and an engine's, that agree on what a call and its error reports read of a body. Dispatch then chooses the same method or fails with the same words, and the same code means the same (`same-code`). **One method's body replaced at all its calls** (`replaced`) |
| `eval/lemmas/Replaced.antt` | the example: `f(f(x))` for `y = f(x); f(y)`, as Verne lowers them, whatever `f` does: at every call of the program (`twice-replaced`), or at a single one (`nested-for-named`) |
| `eval/lemmas/Engines.antt` | the same question without trees: an engine with states of its own, matched to the machine's by a relation, whose turn is one or more of the machine's moves, writes nothing else (`writes-no-more`), ends only where the machine ends (`on-its-way`), and ends where it does (`finishes`). The machine with shortcuts for some states is one (`jump-right`) |
| `lower/proofs/Thrown.antt` | `program-lowers` without its exception for values that the program threw (`program-lowers-all`): what this branch had lost against `main` |
| `eval/lemmas/Endless.antt`, `lower/lemmas/Endless.antt` | two endless programs that print differently mean different things, for code and for whole files |
| `eval/lemmas/Counting.antt`, `lower/lemmas/Counting.antt`, `cli/proofs/Counting.antt` | `i = 1; while true; println(i); global i += 1; end` never ends (`up-never-ends`), its tree shows every number in order (`up-shows`), and `session` writes 1 to 512,409,557,603,043,101 and then says that it ran out of fuel (`session-counts`), from the parsed file on. From the file's bytes: [checked/FromBytes.antt](checked/FromBytes.antt), in no build |

**Limits that are still inside the tree** (read): the parser's depth, told as a syntax error; the depth of a type in a signature, which is at least the parser's, so it is never met; tables of types, declarations, handles and objects with 2^32 entries, and printing something nested 2^60 deep, both told as "not supported". No object is ever freed, so a long loop can fill its table. So "any limits" in the headline means the fuel and the limit on calls. **Outside of `session`:** the computer's memory and the native stack. Without them the process dies, and says nothing.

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
| **By default an endless loop prints nothing:** `while true; println(1); end` writes nothing on the recursion, which gives a statement's effects at its end. `--machine` prints at once | ran, one second each | the contract of `session::step` allows both; crutcher measured the same on crutcher/verne#1671 |
| **Trees or data:** three facts, three fresh agents, one way each. Plain data 108 lines, the whole run's tree 137, bodies' trees 197 | ran, one try each | [measured/](measured/), [TREES-OR-DATA.md](TREES-OR-DATA.md) |
| **What a waiting caller costs** (`f(n) = n == 0 ? 0 : f(n - 1) + 1`, resident memory at depths 5,000 and 25,000): the machine 1.4 KB and about 141 bytes for each more local; the recursion 5.2 KB and about 141. With `x = n + i` for each local, about 250 bytes: 100 of them and 50,000 calls take 1.3 GB on the machine | ran, on the binary of `972d148d`, once each | so `call_depth` doesn't bound memory: at 200,000 calls, by the same slope, 0.3 GB for a small function and 11.5 GB for one with 400 locals |

**What the red team found, run again by me** (on the binary of `972d148d`):

| What | How sure |
|---|---|
| The counting file on the default evaluator: no byte in 8 seconds, 288 MB and growing. With `--machine`: 1,987,034 numbers, 8 MB | ran. `main` has the cure since 12:14 UTC of this night (crutcher/verne#1748 to #1750): there the recursion hands its events on as each step ends (*read*) |
| `p = P(p, p)` forty times: both evaluators grow until they are killed; Julia needs 0.09 s | ran; known, crutcher/verne#1725 |
| `try`, `1` in 14,900 parentheses, `catch`, `end`: told as "try without catch or finally". `validate` sorts errors by position, and the parser's own limit came second | ran; `Endings.antt` looked at the first error only, and is repaired |
| Past the parser's depth: 25 shapes of programs with `1` in 15,000 parentheses. 14 ended within 2 seconds, each after a beginning of what Julia writes. Of the other 11, I let 5 run to their end: the same, after 20 to 48 seconds | ran, on a busy machine |

## Which requests does the real step make already? (D4; read in `EvalIr.antt` and `Reflect.antt`)

The step reaches the process through one lens (`machine_process`), so each request below is a function that could become one.

| Request | Today | What stands in the way |
|---|---|---|
| Write output | one place, `printed` in `run_builtin_at` | **nothing: that no move reads it back is proved** (`Blind`, `Trace.antt`) |
| Read a global | `read_global`; also `named_type`, for errors, and the callee's name | three places, one meaning |
| Write a global | `store`, for a global target | nothing |
| Make an object | `new_cell` | its name is the heap's length, so two makers don't commute (D9) |
| Read or write a field | `call_process`, operators 45 and 46 | printing a mutable value (`materialize`) and reporting one (`own`) read the whole heap |
| Choose a method | `s_apply` | it interns the call's type first, so **a question writes** (D8) |
| Ask for a type | `typeof`, `apply_type` | the same |
| Define a function or a type | `declare_m`, `define_m`, `new_type` | nothing; each is a move of its own |
| Exceptions being handled | `handling`, `rethrow`, `pop_to`, kept in the process | they belong to the task |

So of nine, output is clean and proved, three are single functions with nothing in the way, and types and names (D8, D9) are the real work.

## Decisions, with reasons

1. **The claim is about `session`,** and for all limits at once: the binary's own limits are one case (`session-under`). So both directions can be said: soundness at any limits, and completeness with enough of them.
2. **A tree's end is honest, today's words aren't.** The tree ends with `Own` (Julia's, or the edge of our definition), a run may also end with `limited`. Today's words come from it by a map that forgets (`today_at`). So nothing shipped had to change for the headline.
3. **A part of a run is a record with four laws** (`Phase`), so that a file follows from its statements and a statement from its code. Without it each layer would repeat the proof about fuel.
4. **A body's tree is grown by `move` itself,** with no caller below. P7 wrote its own step by hand, and the red team rightly asked what tied it to Verne. Here a call is seen where `move` pushes a caller, and a caller goes on by the machine's own `lifted`.
5. **A call's node is the callee's first silent step.** With that the two trees are equal, silent steps too, and no notion of "the same up to silent steps" is needed.
6. **The step on plain data is the definition; trees are grown from it.** The reasons, the numbers and the strongest case against are on the verdict's page.
7. **A replaced body is an engine's, not another file's.** The machine reads the bodies from a table that it is given, and the process keeps the program's own list for lowering and for error reports. So the theorem speaks of one program and two tables. Two files differ in that list, and in the lines that their error texts name.
8. **An engine is matched to the machine by a relation, not by a function.** With a function, an engine that drops a frame at a tail call, or forgets a value that nobody reads, wouldn't fit. That those two fit now is a guess: neither was tried.
9. **Limits are asked by a host that keeps its own notes** (`Limits.antt`). Today's fuel counts down inside the state, so a larger budget is another state and not another question. Counting up would make every limit a plain test on states, and `Fuel.antt` (220 lines) would go.

## What failed, and why

- **`stand-in` was hollow for half an hour.** It asked that two bodies show the same end, and an end held the callee's whole machine, with its own frame. Two different bodies never end with the same frame, so the theorem fitted no real case. No check could see that: it was true, proved, and useless. I found it when I tried to use it. Now it compares how the callee ended and the process that it left, and it has a use in the file.
- **Then it was true one way only.** "Everything that this shows, that shows" holds for a silent endless loop and any program at all. "No difference can be seen" has to be asked both ways. I found this when I read my own comment against the statement. `unlike` (`Endless.antt`) now shows that the relation tells two programs apart.

- **"Parsing inside the checker is impossible" was wrong.** The lexer's spec reads a table of the Unicode crate, and `cli` doesn't depend on that crate. I took that for a wall. The red team gave the checker that crate too, and the counting file parses there in two seconds.
- **I looked at the first error only** when I asked whether the parser had met its limit. Three lines above, my comment said "the first error", and I didn't ask what comes second.
- **I called the last theorem one about two files,** until I looked up what a process holds. It holds the bodies.
- **A commit before its check:** `mk.py lower theorem --only NAME` wants the name of a function, and with a lemma's name it stops at once with an error. I read "completed" as "passed" and committed `Thrown.antt` with two mistakes in it. The next commit fixes them.
- **A scratch axiom for the open lemmas:** Rattle refuses a library whose logic differs. A copy with the lemmas as parameters works, and it checks the files for real (breaking `cut_by` there gave errors).

## Next step

1. **Bring the research branch up to `main`.** `main` got 64 commits during this night, and merging it into `rfc02/next` conflicts in 43 files. This branch adds three more, all of them lists of modules. `session`'s spec has kept its meaning (*read*), so I expect the headline to survive (*guess*).
2. **Two files instead of two tables:** no move reads the process's own list of bodies. That is a walk like `Trace.antt` (*guess:* 150 lines). Then `twice-replaced` holds for files, but for lines in error texts.
3. **An engine with calls of its own,** for example without a frame for a tail call (RFC 13), as an instance of `Engines.antt` (*guess:* it fits; not tried).
