# Review brief: RFC 02, The machine: frames, roots, handlers and effects as data, before M8

This brief is the whole prompt for a fresh Opus session that reviews RFC 02 critically. It needs nothing
from the conversation that produced the drafts: the common instructions say how to set up and what done
means, and the section after them says what is specific to this RFC.

## Common instructions

**What Verne is.** Verne (repo `crutcher/verne`) is Julia
1.14's core, written in Rattle (a verified language that looks like Rust) with specs and proofs in AnTT (a
cubical type theory that looks like Agda). Read `AGENTS.md` and `docs/SPEC.md` first. Milestones: M6
types, M7 functions and dispatch (landing now, as issue #740), M8 heap and arrays (the collector,
`Vector`, `String`), M9 parametric types, M10 exceptions and text (`try`/`catch`), M11 modules and the
CLI, M12 metaprogramming (`docs/SPEC.md:244-256`).

**What you are reviewing.** On 2026-12-23 nine research agents studied what will bite Verne far down the
roadmap, and their reports were combined into eleven scratch RFCs. No build or proof was run for them,
so every cost in them is a forecast. Your job is to find out whether this RFC is right, and to say so at
its top.

**Setup.**
- The drafts are on the local branch `scratch/frontier`, which is checked out in a worktree of
  its own. Don't check that branch out again and
  don't commit to it. Work on a branch of your own cut from it. If the session started you in a worktree
  whose branch was cut from `scratch/frontier` (`git merge-base --is-ancestor scratch/frontier HEAD`
  succeeds), that branch is yours; rename it with `git branch -m review/rfc-02`. Otherwise make one:
  `git worktree add ../review-rfc-02 -b review/rfc-02 scratch/frontier`.
  Your RFC is 02.
- Paths in the RFCs without a prefix are under `crates/verne/`. Line numbers are at `7f00e9a`, the
  commit `scratch/frontier` was cut from; `main` may have moved since. Check against `7f00e9a` (for
  example `git show 7f00e9a:crates/verne/eval/specs/Eval.antt | sed -n 340,355p`), and note anything that
  changed on `main` since.
- The reference Julia is `julia +1.14.0-rc1` (through juliaup). Plain `julia` is 1.12.6: never use it as
  the reference. Julia's source is in a Julia checkout; read it at the tag
  (`git -C JULIA show v1.14.0-rc1:base/special/pow.jl`), since the checkout's branch
  carries other work. Don't change that checkout.
- The Rattle and AnTT skills, and the `verne` skill, say how to read and write `.rt` and `.antt` files.
  Load them before reading proofs. `docs/PITFALLS.md` lists what has cost a build cycle here.

**Builds.** Run one only if the experiment needs it. Keep 16 of the machine's 32 vCPUs clear: run Bazel
directly as `nice -n 19 taskset -c 16-31 bazel ...` (every review uses the same cores, so several running
at once still leave 0–15 clear), never through Slurm or `jx submit`, and run `bazel shutdown` when done,
since the server keeps the cap. In a worktree, Bazel finds Rattle only through a `user.bazelrc` holding
`common --override_module=rattle=RATTLE/rattle`, RATTLE being the absolute path of the Rattle checkout (`docs/TOOLCHAIN.md`). Run
anything longer than two minutes in the background.

**What to do.**
1. **Check every claim** in the RFC against the code at `7f00e9a` and against Julia 1.14.0-rc1. Record
   each in a table appended to the RFC, "Review: claims checked": the claim, *confirmed*, *wrong* or
   *partly*, and the evidence (a `file:line`, or the Julia snippet and its output).
2. **Find what is wrong or missing:** counterexamples, a cheaper alternative, hidden costs,
   interactions with other milestones, prior art the RFC missed, and whether the stated decide-by point is
   right.
3. **Run the RFC's experiment** if it fits in this session. Report what you measured, separately from
   what you forecast. If it doesn't fit, say what it would take, and run the part that does.
4. **Edit the RFC** so it is right: fix wrong claims, add what's missing, keep the layout above. If the
   experiment changed the argument, the Problem, Proposal and Decide-by sections say so.
5. **Write the verdict** at the top, replacing the "pending review" block:
   `> **Verdict: adopt | revise | drop.** <date>, Opus review of <commit>.` and three to six bullets of
   reasons. *Revise* names what must change before it can be adopted.

**Limits.**
- Edit only your RFC (`docs/frontier/rfcs/02-the-machine.md`). Put experiment files under
  `docs/frontier/reviews/02/`, or, for changes to crates, in separate commits titled `spike: ...`, so the
  RFC edit can be taken alone. If another RFC, the index or a quick fix needs a change, say so in your
  RFC's "Related proposals" section; don't edit them.
- Commit on `review/rfc-02`, with messages that end
  `Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>`. Don't merge into `scratch/frontier`.
- Don't push, open pull requests, file issues, or comment anywhere on GitHub or JuliaLang. The
  maintainer decides what becomes public.
- Never write the user's email address into any file or message.

**Done means:** the verdict block at the top, the claims table at the bottom, the experiment run or
scoped, commits on `review/rfc-02`, and a final message that gives the branch, the last commit, the
verdict, and anything the maintainer has to decide.

## This RFC

### The file and its sources

- The RFC: `docs/frontier/rfcs/02-the-machine.md`.
- The research it draws on: `docs/frontier/research/control.md` (R3–R7, P1, P3), `heap.md` (R1, P2),
  `foreign.md` (R1, RFC A), `perf.md` (R2, R6, P1), `proofeng.md` (R3, R5, P2). Probes:
  `docs/frontier/research/probes/control/probe/*.jl` (with their `.out`), `probes/foreign/o.jl`.
- The code: `crates/verne/eval/specs/EvalIr.antt` (`runner`, `depth`, `run_from_with`),
  `eval/src/eval_ir.rt` (`run_callee`, `run_from`, `step`), `eval/proofs/Calls.antt`,
  `eval/lemmas/Walk.antt`, `eval/proofs/Invariants.antt`, `lower/proofs/Refine.antt` (`Sim`, `Supp`),
  `cli/src/session.rt` (`ran`), `cli/src/lib.rt` (`FUEL`, `interpret_deep`), `cli/verne/src/main.rt`.
- Issues (read-only): #344 (the spike that recommended this, §5.6), #336, #654, #665, #663, #664, #27,
  #313, #353, #556.

### Claims to check first

1. **Calls recurse on the native stack, in spec and code:** `runner` (`EvalIr.antt:499-501`),
   `run_callee` (`eval_ir.rt:602-627`), the 1 GiB thread (`cli/src/lib.rt:344`,
   `cli/verne/src/main.rt:97`), `depth = 100000` (`EvalIr.antt:494-495`).
2. **No collector could see the caller's live values.** Confirm that the caller's frame and evaluated
   arguments are only in Rust locals during a call, and that nothing in the spec `Machine` holds them.
3. **#344 recommended a frame stack and #336 adopted only part of it.** Read #344's §5.6 and #336, and
   check the RFC's account.
4. **Fuel through calls:** callee budget `f - 1`, caller not charged (`eval_ir.rt:929`), so total work is
   unbounded while any one loop is capped. Confirm with a two-function program on the `verne` binary
   (`bazel-bin/crates/verne/cli/verne/verne`, built from `main` on
   2026-12-23 morning; it supports only M4–M7's subset).
5. **Output is collected and emitted at the end**, stdout before stderr (`cli/src/session.rt:41-55`).
   Rerun quick fix 11's program (`docs/frontier/quick-fixes/11-stream-interleaving.md`).
6. **The refinement proof's throw conclusions:** `Sim … (rv.threw y)` at `Refine.antt:149` and 22
   `ended (finished (thrown …` conclusions. Is naming `Unwinds` now really enough to make M10 cheap?
7. **Julia's `println` and tasks:** the claim that `println` switches tasks on a pipe or pty but not a
   file comes unchecked from the control report. Check it on 1.14.0-rc1 (the control probes do part).

### Questions to press on

- **Does `step` really stay frame-local?** Calls, returns and throws are exactly where today's proofs
  lean on recursion. How much of `Refine.antt` is about calls today (the `Supp` gaps mean user calls
  aren't covered, but builtin calls are)?
- **Is the spec-level stack necessary,** or does the code-only stack with a recursive spec (the third
  alternative) suffice for M8, with the collector's roots computed from the recursion's pending frames?
  The RFC says GC and handler claims "want" the stack in the spec; make that argument precise or refute it.
- **Effects as requests:** does `Blocked(request, machine)` fit Rattle's `total`/`partial` split and
  #313's existing contract? Is a `#![total]` step with a partial driver provable today?
- **Cost.** The cost-if-late is a forecast by three streams, none measured. What's the best estimate you
  can make from the code, and what would make it cheaper to do at M8 itself?
- **What's missing:** coroutines/generators, `@async` in the prelude, `Base.invokelatest`, world-age
  changes mid-call (`eval` inside a function), and macro expansion calling back into the evaluator
  (M12). Does the proposed `Activation` cover them?
- **The decide-by point.** Is "before M8's first layer" right? Does M7's remaining work (#740 layers)
  make it more or less expensive each week?

### The experiment

The RFC has two independent spikes; the first is the important one.

1. **The stack-machine `walk`.** In a scratch copy, restate `walk` and `run_from-walk`
   (`eval/lemmas/Walk.antt`) over a `Machine` with a stack, add `Control.call` and `returned` (no
   handlers), and re-check the builtin-only simulation lemmas of `Refine.antt`. Measure the lines of
   `Refine.antt`, `Calls.antt` and `Walk.antt` that fail, the check time before and after, `fib(25)`
   speed, and the deepest recursion reached without a 1 GiB thread. This needs builds: follow the build
   rules, and put the code in `spike:` commits. If a full re-check doesn't fit, check `Walk.antt` and
   `Calls.antt` and sample `Refine.antt`'s lemmas, and say what was sampled.
2. **The IO half** (if time allows): a toy machine (print, read line, call, return) with explicit frames,
   a `#![total]` `step` and a partial driver over `StdinSession`/`StdoutSession`; check that "the writes
   are the requests in order" proves.

What decides it: most builtin-only lemmas surviving supports the proposal; a large share failing because
`step` can't stay frame-local favours the code-only stack until M8.

### Watch out for

- `main` moves daily with #740's layers; `eval_ir.rt` and `Refine.antt` line numbers drift. Check at
  `7f00e9a`, and rebase the experiment on current `main` only if you note it.
- `Refine.antt` is over 5,000 lines and slow to check. Time a baseline first, and run long checks in the
  background with the build rules (`nice -n 19 taskset -c 16-31`, then `bazel shutdown`).
- Two RFC 02 claims have quick-fix drafts (11 and 05); check them but don't edit those files.
