# Review brief: RFC 11, Proofs about Julia programs, and Verne's specs as a published semantics

This brief is the whole prompt for a fresh Opus session that reviews RFC 11 on the local branch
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
  succeeds), that branch is yours; rename it with `git branch -m review/rfc-11`. Otherwise make one:
  `git worktree add ../review-rfc-11 -b review/rfc-11 scratch/frontier`.
  Your RFC is 11.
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
- Edit only your RFC (`docs/frontier/rfcs/11-proofs-about-programs.md`). Put experiment files under
  `docs/frontier/reviews/11/`, or, for changes to crates, in separate commits titled `spike: ...`, so the
  RFC edit can be taken alone. If another RFC, the index or a quick fix needs a change, say so in your
  RFC's "Related proposals" section; don't edit them.
- Commit on `review/rfc-11`, with messages that end
  `Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>`. Don't merge into `scratch/frontier`.
- Don't push, open pull requests, file issues, or comment anywhere on GitHub or JuliaLang. The
  maintainer decides what becomes public.
- Never write the user's email address into any file or message.

**Done means:** the verdict block at the top, the claims table at the bottom, the experiment run or
scoped, commits on `review/rfc-11`, and a final message that gives the branch, the last commit, the
verdict, and anything the maintainer has to decide.

## This RFC

### The file and its sources

- The RFC: `docs/frontier/rfcs/11-proofs-about-programs.md`.
- Research it draws on: `docs/frontier/research/programs.md` (all).
- Code: `crates/verne/lower/proofs/Refine.antt` (`lower-refines`, `Refines`, `Supp`),
  `crates/verne/lower/specs/Reval.antt` (`reval`, `while_r`), `crates/verne/lower/specs/Lower.antt`
  (`lw.fuel`), `crates/verne/lower/lemmas/RunAt.antt`, `crates/verne/eval/specs/EvalIr.antt`
  (`run_from_with`, `runner`, `depth`), `crates/verne/eval/lemmas/Walk.antt`,
  `crates/verne/lower/proofs/EvalFuel.antt`, `crates/verne/eval/specs/Builtins.antt` (`field_of`),
  `crates/verne/dispatch/specs/`.
- Issues: #101 (horizon), #346 (fuel monotonicity), #356 (Jules and Juliette spike); read them with `gh`
  (read only).

### Claims to check first

1. **`lower-refines`'s statement** (`Refine.antt:5038`) and its premises, and that `Refines` claims nothing
   for a starved run (`Refine.antt:5022-5026`).
2. **What `reval` covers:** `while_r` (`Reval.antt:289`), and that a call runs no method bodies; `Supp` is
   `⊥` for the five definition forms (`Refine.antt:4712-4716`).
3. **`lower-refines` can't be used from another crate:** `lower/lemmas/` holds only `RunAt.antt`. Check how
   SPEC and the crate rules restrict imports from `proofs/`.
4. **Fuel reaches callees:** `run_from_with` (`EvalIr.antt:475-477`) and `runner` (`:494-500`), and why
   that blocks generalising `Walk.antt` without #346.
5. **`lw.fuel = 2^60`** (`Lower.antt:678`), and the demonstrator's bound `n < 2^59`: derive the bound, or
   correct it.
6. **External claims:** the julia-in-lean numbers (8,838 properties, 7,072 proven, 745 refuted, 107 issues)
   and the "no broad formal semantics of Julia" claim. Reading public web pages is fine; posting is not.

### Questions to press on

- **Contract arithmetic.** The draft says contracts use mathematical integers, *and* that running them as
  assertions under reference Julia gives differential testing for free. Under real Julia, `@ensures
  result >= n` evaluates with wrapping `Int64`. Is the free differential test real only if the macros
  expand to `BigInt` arithmetic? Say which, and fix the RFC.
- **Resolution premises against Julia 1.14's world age.** `docs/design/world-age.md` records that 1.14
  snapshots worlds at top-level statements and `latestworld`. Is the world-frame lemma ("entries whose
  first world is after `w` don't change dispatch in `w`") true of Verne's dispatch spec today? Try to state
  it precisely over `dispatch/specs`.
- **Does `lower` normalise in the AnTT kernel on a real program?** This decides whether claims start from
  source bytes. If it doesn't, the RFC's near horizon changes.
- **"Main does not bind `<` or `+`".** The IR reads builtins as Main globals through `read_global`. How is
  this side condition stated, and does it survive M11's prelude?
- **The decide-by.** "After RFC 04" except two small parts. Is exporting `lower-refines` really
  independent of RFC 04's ADR?
- **Missing alternatives or prior art** (for example the K framework's reachability logic, or CakeML's
  characteristic formulae) and whether AnTT can host them.

### The experiment

Two pieces. The rendered-area piece fits in one session (a two-page document for `while`, `break` and
`continue`, under `docs/frontier/reviews/11/`). For the demonstrator, first run the cheap decisive check:
in a scratch AnTT file that imports the `lower` specs, ask the kernel to compute `lw.lower` on the
demonstrator's resolved tree by `refl`, and time it. Then attempt the `while_r` invariant lemma. A full
proof is forecast at 150–400 lines; if it doesn't fit, report how far it got and what is missing.
*Supports* the near horizon if `lower` computes and the invariant closes; *refutes* the "from source
bytes" part if `lower` won't normalise.

### Watch out for

- `lower-refines` lives in `proofs/`, which other crates can't import. A demonstrator outside the `lower`
  crate needs it re-exported first (a `spike:` commit) or must live in `lower/proofs/`.
- `Refine.antt` is over 5,000 lines; an edit there rechecks the whole crate. Keep scratch proofs in their
  own file, and check them with the `.dev` target (`bazel run //crates/verne/lower:lower.dev`) under the
  common build rules.
- AnTT has a step limit; very large normalisations fail rather than run long. Report the error if so.
