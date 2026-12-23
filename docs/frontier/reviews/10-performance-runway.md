# Review brief: RFC 10, A performance runway that keeps the contracts

This brief is the whole prompt for a fresh Opus session that reviews RFC 10 on the local branch
`scratch/frontier`. It needs nothing from the conversation that produced the drafts: the common
instructions say how to work, and the section after them says what this RFC needs.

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
  succeeds), that branch is yours; rename it with `git branch -m review/rfc-10`. Otherwise make one:
  `git worktree add ../review-rfc-10 -b review/rfc-10 scratch/frontier`.
  Your RFC is 10.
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
- Edit only your RFC (`docs/frontier/rfcs/10-performance-runway.md`). Put experiment files under
  `docs/frontier/reviews/10/`, or, for changes to crates, in separate commits titled `spike: ...`, so the
  RFC edit can be taken alone. If another RFC, the index or a quick fix needs a change, say so in your
  RFC's "Related proposals" section; don't edit them.
- Commit on `review/rfc-10`, with messages that end
  `Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>`. Don't merge into `scratch/frontier`.
- Don't push, open pull requests, file issues, or comment anywhere on GitHub or JuliaLang. The
  maintainer decides what becomes public.
- Never write the user's email address into any file or message.

**Done means:** the verdict block at the top, the claims table at the bottom, the experiment run or
scoped, commits on `review/rfc-10`, and a final message that gives the branch, the last commit, the
verdict, and anything the maintainer has to decide.

## This RFC

### The file and its sources

- The RFC: `docs/frontier/rfcs/10-performance-runway.md`.
- Research it draws on: `docs/frontier/research/perf.md` (all), `base.md` (§2.4, load measurements).
- Probes: `docs/frontier/research/probes/perf/` (kernels `loop.jl`, `collatz.jl`, `fib.jl`, `nested.jl`,
  `disp.jl`; size sweeps from `gen.py`; the `r_*` timing variants; `samp.sh`, `agg.py` and `loop.gdb` for
  gdb sampling, with samples kept in `out/`), and `probes/base/` (`gen.py` makes the larger load programs).
- Code: `crates/verne/eval/src/eval.rt` (`base_name`, `read_global`), `crates/verne/types/src/{type_of,lib,builtins}.rt`,
  `crates/verne/eval/src/eval_ir.rt` (`apply`), `crates/verne/dispatch/src/lib.rt`, `crates/verne/cli/src/lib.rt`
  (`FUEL`), `crates/verne/cli/verne/BUILD.bazel`; Rattle's `bazel/rules.bzl` and `docs/REFERENCE.md`.

### Claims to check first

1. **The lookup path:** `base_name` asks `type_value` before `op_of` (`eval/src/eval.rt:134-146`), and
   `type_value` builds each of the 35 builtin `Decl`s (`types/src/type_of.rt:140`, `types/src/lib.rt:150`,
   `types/src/builtins.rt:11`).
2. **77% of samples in lookup, and 4× from the workaround** (binding `P = +; L = <; R = %; T = *` as Main
   globals). The 77% came from 94 gdb samples; the 4× needs only the built binary and is cheap to rerun.
3. **The fuel limit:** `FUEL = 1000000` (`cli/src/lib.rt:35`), and a single loop of about 100,000
   iterations runs out. Run `research/probes/perf/r_loop_100000.jl` and `r_loop_200000.jl`.
4. **#664's text is stale** (callees get `2³²`), against `runner` in `eval/specs/EvalIr.antt:494-500`.
5. **No `o3`** in `cli/verne/BUILD.bazel`, and what Rattle's rule gives a proved binary without it
   (`rattle/bazel/rules.bzl:12` and the code around line 120).
6. **Per-call cost grows with program size:** about 50 ns per declared type and 270 ns per method, from
   `well_formed` over the whole store (`types/src/lib.rt:227`) and one shared method table.

### Questions to press on

- **Does the observation rule hold up?** The draft says `spec.apply` interning into the returned store, and
  per-statement fuel, block caches and fused statements. Read `EvalIr.antt`'s `apply` and #352's plan:
  could #352's leaf cache be proved equal to search under today's spec after all, for instance by
  interning eagerly?
- **Fuel at back-edges and calls only.** What does that do to `lower-refines`, whose statement is
  `eval_ir (k + f)`? Does it interact with RFC 01's aborts or RFC 02's single budget?
- **Is 77% robust?** 94 samples on a loaded machine. Rerun the sampler (gdb; `perf` is blocked here) if a
  binary is available, and report the confidence.
- **`o3` and presubmit time.** Does `o3` change proof time, or only code generation? Does it change any
  verdict?
- **Is there a reasonable target?** The draft offers "within 3× of `julia --compile=min`". Is it
  reachable with stages 0–1, given the measured 10–20×?
- **Missing alternatives**, and whether "stage 0 now" competes with M7 work for review time.

### The experiment

Under one session, with builds under the common rules (`nice -n 19 taskset -c 16-31 bazel ...`, then
`bazel shutdown`; in your worktree, the `user.bazelrc` override first). First check whether
`bazel-bin/crates/verne/cli/verne/verne` exists and matches `7f00e9a`
(`git log -1` in that checkout, and the file's date); if it does, use it for the baseline. Then:

1. Build `//crates/verne/cli/verne:verne` with `o3 = True` (a `spike:` commit), and an `_unproved` target
   with `base_name` checking builtins before type names.
2. Run the kernels (nested loops 400 × 1000, collatz to 10,000, fib(25), the dispatch loop), three runs
   each, pinned with `taskset -c 16-31` as the builds are.
3. Confirm from `bazel aquery` or the build log what optimisation level the proved binary gets today.

*Supports* stage 0 if `o3` and the reorder together give a factor of several with no contract change.
*Refutes* "lookup dominates" if the reorder gives much less than 4×. Record measured numbers separately
from the draft's forecasts, with the machine's load average at the time.

### Watch out for

- The machine is shared and loaded: report load averages, use several runs, and expect ±20%.
- A proved build of `verne` rechecks every crate whose proofs aren't cached; that can take a long time.
  Run it in the background, and prefer `_unproved` targets for timing experiments where the contract
  doesn't change.
- Never commit an `_unproved` or `proved = False` change outside a `spike:` commit; `AGENTS.md` forbids
  them on shipped targets.
- `bazel shutdown` at the end, or the server keeps the CPU cap and nice level.
