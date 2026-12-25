# S10: does the tree hold up at the size of Verne's real machine?

## Forecast (written after reading the spec and the lemmas, before any definition or proof; not changed since)

**Shape.** The tree is grown by the real `move`, with every fuel in the state set to a constant (one step's worth for the running activation)
and with room for one more caller than there are. So `move` isn't copied, and the tree knows neither limit. A seed is the events still to show
and what the last move came to: a move is one silent step, then one visible node an event, and `ret` holds the result and the machine with its trace out.
One lemma carries it: **mapping any `g` over every fuel in the state commutes with a move.** With `g` constant it erases fuel, and with `g = + d` it is "more fuel changes nothing".

| Step | Lines | Seconds | What I expect |
|---|---|---|---|
| 1. The tree, over `RattleTrees` | 60 | < 1 | works at the first or second try |
| 2. `s_run` is a finite observation of it | 200, of them 90 for "a move doesn't see the fuel" and 40 for the depth | 5 | works; `Trace.antt` gives the output, `Laws.antt` that no limit is caught |
| 3. #346 with method bodies | 40 | 1 | works, but **the tree is a detour**: it only says that two *finished* runs agree, not that more fuel still finishes. The fuel lemma says both |
| 4. `run_program`, by `Agree.antt` | 25 | < 1 | works, one theorem and two corollaries |
| 5. The code's loop | sketch | | the loop invariant is easy; the code's contracts speak of `weight` and fuel, so a loop without fuel needs a `move_one` without it |

**What will fail or hurt:** `grind` once `move` is open (so splits by hand and `rw`); equations between records with one field changed; the depth limit more than
the fuel, since at the limit the two machines really do different things. All of `eval/lemmas` with the new file: under 60 s on 8 cores.

## Result

**Yes, it holds up, and it is cheap.** All five steps are proved on the real `move`, with handlers and method calls: no axiom, no hole, and `EvalIr.antt` unchanged.
Files under `crates/verne/eval`. All of `eval`'s specs, lemmas and proofs pass
`rattle contracts` and `rattle theorem --trial`. **There is no Bazel verdict** (Bazel was off limits), and `lower` and `cli` weren't tried; B2 says they are broken already.

| Step | Forecast | Result, lines without blanks and comments |
|---|---|---|
| 1. The tree, over `RattleTrees` | 60 | about 60, in `specs/Meaning.antt` (75, with the statements). Passed at the first run |
| 2. `s_run` is a finite look at it | 200 | about 230: 146 of `lemmas/Fuel.antt` (184), and 83 of `lemmas/Meaning.antt` (311) |
| 3. #346 with method bodies | 40 | about 50, in the two |
| 4. `run_program` | 25 | 2 for the corollary by `Agree.antt`; about 90 for the program's own tree (the report of an exception, through `>>=`), not foreseen |
| 5. The code's loop | a sketch | **proved**: 10 lines of code, 24 of proof, 45 of lemmas |
| The converse, which I added | | 75 |
| Seconds, for the three AnTT files | about 7 | **about 0.35**, one thread, cold. `Trace.antt` alone takes 0.9; all of `eval`'s specs take 23, and took 23 without these files |

Shares are counted by section, roughly. **Wrong in the forecast:** the depth limit was no trouble, since `Laws.antt` has that a limit ends the run; and `grind` proved
in one line each that the report of an exception doesn't see the trace. Steps 1 and 2 are well inside the kill criterion.

**How the fuel leaves `move`:** it isn't copied. The tree is grown by `move` with a fuel of 1 for the running activation, 0 for the callers, and room for one more caller than
there are, so it can meet no limit. A move is a silent node, then one node an event; `ret` holds the result and the machine without its trace.

## What each theorem covers, for those who build on it

| Theorem | Says | Doesn't say |
|---|---|---|
| `move-refuel` | any `g : ℕ → ℕ` over every fuel in a state commutes with a move that has fuel | a different `g` for each caller |
| `move-room`, `s_go-room` | **the depth limit, settled:** two limits give the same move, and the same run, unless the smaller is met; then the run ends with `StackOverflowError` | what would have come after |
| `s_go-seen` | for any fuel, limit and number of moves, a run that didn't overflow shows what some number of nodes shows. **Out of fuel counts too:** what it wrote is what the tree shows so far | the start needs an empty trace |
| `run_at-shows`, `s_run_program-shows`, `run_program-shows` | **one meaning, `program ci bs`:** any run of the machine (any limit) or of the recursion (at `depth`) that met no limit is a finite look at it | the roots `eval_ir` and `eval_ir_in`: **not stated**, though `s_go-seen` applies |
| `runs-same` | two runs of the machine that met no limit are equal: result, output and process, whatever their fuel and limits (for the recursion, use `shows-same`) | anything if one met a limit |
| `s_run-more`, `run_program-more` | **#346:** a run that didn't run out is the same with `d` more fuel, method bodies included, `StackOverflowError` too | the AST's `specs.eval`, the other half of #346; and `eval_ir_in` |
| `ends-runs` | the converse: an end that the machine's tree shows, other than a limit, is reached with some fuel and some limit | the same for `program`, after the report; and for the output of a program that never ends |
| `s_run_free`'s contract | below | |

"Met no limit" is read off the result at the roots (`Unlimited`), so a program that itself throws `StackOverflowError()` is left out as well.
Bugs planted and refused: no fuel in the tree's move, no room in it, the last move's events dropped, the exception's report dropped, a loop that gives no fuel.

## Step 5: the code's loop, with no fuel

`s_run_free` in `src/eval_ir.rt` is `s_run`'s loop with `#[partial]`, and `s.fuel = 1` before each `move_one`, whose contract is as it was. It promises: if it returns, and not with
the limit on calls, then `Ends_as`: the events added are those that the tree shows, and the tree ends there, with this result and machine. The invariant is one
line ("what the run ends as from here, it ends as from the start"), with no `weight` and no measure. `ends-shows` takes that to `program`. Left:

- **It is a trick:** the `fuel` fields stay and are written. To drop them, `move` changes, and `Machine`, `Agree` and `Trace` with it; or the fuel moves out of the state and a count of
  moves takes its place, which isn't today's fuel (each activation has its own) and so would break exact agreement at out-of-fuel.
- It says nothing of a run that never returns. For such a program a host needs `s_listen` over the tree: each pause shows a further part. Not tried.
- It keeps the limit on calls. Nothing calls it, and it was neither compiled nor run.

## Did the tree help with #346?

**No, it was a detour, as forecast.** The tree says that two runs that *ended* agree. It can't say that a run with more fuel still ends, which is the other half.
`move-refuel` with `g = + d` gives both, in about 50 lines, without the tree; with `g = 0` it gives the tree. **So that lemma is the thing to keep,** and `Fuel.antt` could land
for #346 by itself: it needs only `refuel` and `with_fuel` of `Meaning.antt`. On `main`, without handlers, it would have to be cut down.

## What hurt

- The program's end: `ended` adds an event after the run, so the program is two trees, and a look at a `>>=` had to be proved. `RattleTrees` has no observer.
- Checking without Bazel: contracts of 14 crates made by hand (`mkdeps.sh`, beside this page, two minutes, 7 GB of state); then `eval.sh contracts` (8 s) and `eval.sh theorem`.
- `no` is a constructor, and a tuple beside `≡` wants its type. No more than that.

## What it means for the design

1. **`program` can be what a run means,** with fuel a matter of each evaluator's proof. A third engine owes one theorem: its runs are looks at `program`.
2. **Fuel leaves the statement, not the proof.** `Agree.antt` is still an induction on fuel, and it is what puts the recursion under the tree.
3. **State theorems with looks (`Shows`), not as equations of trees.** The silent nodes count moves, so an engine with fused instructions has another tree and the same looks.
4. **`RattleTrees` is enough,** and S6's own tree wasn't needed. `watch` stops at a choice with several ways, so threads need another observer.
5. **The tree has no input.** No event has an answer. A read would change `Moved`, which has nowhere to wait.
