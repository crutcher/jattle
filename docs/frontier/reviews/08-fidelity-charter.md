# Review brief: RFC 08, What "the same as Julia" means: a fidelity contract, numerics as Julia's source, and version as data

This brief is the whole prompt for a fresh Opus session that reviews RFC 08 on the local branch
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
  succeeds), that branch is yours; rename it with `git branch -m review/rfc-08`. Otherwise make one:
  `git worktree add ../review-rfc-08 -b review/rfc-08 scratch/frontier`.
  Your RFC is 08.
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
- Edit only your RFC (`docs/frontier/rfcs/08-fidelity-charter.md`). Put experiment files under
  `docs/frontier/reviews/08/`, or, for changes to crates, in separate commits titled `spike: ...`, so the
  RFC edit can be taken alone. If another RFC, the index or a quick fix needs a change, say so in your
  RFC's "Related proposals" section; don't edit them.
- Commit on `review/rfc-08`, with messages that end
  `Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>`. Don't merge into `scratch/frontier`.
- Don't push, open pull requests, file issues, or comment anywhere on GitHub or JuliaLang. The
  maintainer decides what becomes public.
- Never write the user's email address into any file or message.

**Done means:** the verdict block at the top, the claims table at the bottom, the experiment run or
scoped, commits on `review/rfc-08`, and a final message that gives the branch, the last commit, the
verdict, and anything the maintainer has to decide.

## This RFC

### The file and its sources

- The RFC: `docs/frontier/rfcs/08-fidelity-charter.md`.
- Research it draws on: `docs/frontier/research/fidelity.md` (all), `control.md` (R5, §2.3),
  `foreign.md` (R7, §2.4), `heap.md` (R8).
- Probes: `docs/frontier/research/probes/fidelity/` (`drift.sh`, `libm.jl`, `libm_s.jl`, `p2.jl`–`p4.jl`,
  `probe.jl`), with kept outputs in `out/`: `p4.out` (the three `sum` runs), `rc1.diff`, `nightly.diff`,
  `v112.diff` (the corpus drift), and `libm_rc1_vs_nightly.txt.gz` (19,923 rows of
  `function input rc1-bits nightly-bits`). `docs/frontier/research/SOURCES.md` says how to regenerate the
  large outputs that were left out.

### Claims to check first

1. **The three `sum` values** for `v = [1/i for i in 1:1000]`: native `…344`, `--compile=min` `…343`
   (equal to `foldl`), `-C x86-64 --sysimage-native-code=no` `…346`. The last run takes minutes; run it in
   the background.
2. **#793's premise is wrong for 1.14.** Read `gh issue view 793` (read only), then
   `base/special/pow.jl:58-84` and `base/intfuncs.jl:453-479` at the tag. Check `1.1^30` against thirty
   rounded multiplications, and what `x^2` with a literal lowers to.
3. **The corrected sweep counts.** The draft says the fidelity report's "7 of the sampled inputs" (no FMA)
   and "8 of 200,000" (nightly against rc1) were wrong, and gives 2,793 of 360,000 and 6,370 / 6,372 /
   7,181 of 200,000 instead, all 1 ulp. Recheck from the kept `.gz`, and by regenerating the rc1 side with
   `probes/fidelity/libm.jl` (seeded, so the inputs repeat).
4. **Output order:** `E a b` into a file, `a E b` into a pipe, for a script writing `a` (stdout), `E`
   (stderr), `b` (stdout).
5. **`docs/design/numbers.md:11`**: the draft now says "all correctly rounded" is in the `BigFloat` row
   only, and that `numbers.md` has no `Float64` math plan. Confirm, and check whether any other doc or
   issue plans correctly rounded `Float64` math.
6. **Closure names:** `f = x->x; println(f)` as a script prints `#1` on rc1 and `#2` on 1.12.6.
7. **Corpus drift:** rc1 and the nightly match all 106 corpus programs; 1.12.6 differs on 22.

### Questions to press on

- **Is there a Julia command line that realises the profile?** The profile wants FMA-fused `muladd` *and*
  sequential `@simd`. The draft takes "sequential" from what `--compile=min` printed. Find out *why*
  `--compile=min` gave `foldl`'s answer: is `@simd` really evaluated sequentially there, or did it miss the
  sysimage's vectorised code for this call by chance? Try other lengths, `Float32`, `prod`, `maximum`,
  `mapreduce` and a user-written `@simd` loop. If no single flag set gives the profile, the harness has
  no oracle for Profile-class lines, and the proposal must say how they are checked.
- **What else does `--compile=min` change?** Error texts, warnings, closure numbering, stack traces,
  timeouts. If the harness runs Julia with profile flags, every expectation is regenerated under them.
- **Cost of math as Julia prelude code.** Verne runs about 2–3 million IR statements per second (RFC 10).
  How long would an interpreted `exp` take, and would 10^6-input difftests be practical?
- **The four classes.** Is "Refused" the same as SPEC's "fail with a clear 'not supported' error"? Which
  class does the order of a `Dict` with string keys fall in (content hash, so Exact) against one with
  mutable keys (Refused)?
- **The decide-by points.** Is "before M8's `sum`" early enough, given that M7 closures already need the
  naming decision? Is #793's rewrite really the only part that is urgent?
- **Missing alternatives.** For example, defining Verne's `sum` as Julia's pairwise algorithm with a stated
  block size and *no* SIMD, and checking it against `--compile=min` only.

### The experiment

The RFC lists four pieces. Pieces 1 (measure the ill-defined set), 3 (land the drift script and seed the
ledger, as files under `docs/frontier/reviews/08/`, not in `tools/`) and 4 (type hashes) fit in one
session. For piece 2, an exact-rational Python model of `pow_body(::Float64, ::Integer)` difftested on
10^5–10^6 inputs fits; a RattleIeee transcription probably doesn't, so say what it would take. A run
*supports* the RFC if the varying lines fall into the four classes and the intrinsic set suffices for
`pow_body`; it *refutes* it if lines vary inside the profile, or `pow_body` needs operations outside the set.

### Watch out for

- **Compare 64-bit patterns as strings or integers, never as awk numbers.** That mistake produced the
  report's wrong counts: awk reads `4604789447212677888` as a double and loses the low bits.
- Plain `julia` is 1.12.6. The nightly in `~/.local/opt/julia-nightly-20261223` is a later build than the
  report's 1.15.0-DEV.1397, so its numbers may differ; say which you used.
- `--sysimage-native-code=no` takes minutes per program. Run whole-corpus passes in the background.
- Don't edit `tests/conformance/`, `tools/` or `docs/SPEC.md`; propose changes in the RFC.
