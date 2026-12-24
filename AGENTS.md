# Working in this repository

Verne is Julia's core, written in Rattle and verified as it is built. Read [the spec](docs/SPEC.md)
first: it says what each part claims, and what counts as done.

The plan and the process live in GitHub issues. Start at the pinned entry issue,
[#246](https://github.com/crutcher/verne/issues/246): the epics that order all open work, how work
lands, and how to pick up where the last session stopped (#39 holds the current state).
[The meta-cycle](docs/META_CYCLE.md) maps what is done every time something happens, and what is done
every so often (rechecks, tracker refreshes, parsimony scans, back-ports), with the evidence of each.

## The reference is Julia 1.14

Verne follows Julia 1.14, at the version in `tools/reference_julia`, and no other. Take every claim
about what Julia does from that version, run through `tools/shell/julia_probe.sh`, or from its source
at that tag. Plain `julia` may be an older one. Use other versions only to compare on purpose, such as
to date a bug, and name the version beside the result.

Julia 1.14 itself reads code as edition 1.13, without a warning, in two cases:

- `Meta.parse` and `Meta.parseall` without `mod`: pass `mod=Main` or `mod=Base`.
- Code run in a module made by `Module()`: first call `Core.set_edition(m, Base.LATEST_EDITION)`.

There, 1.14's syntax (`typegroup`, `+%`, `break` with a label) is an error, which `parseall` returns
as an `:error` expression instead of throwing. After parsing files, check that there is none.

## Before writing code

Rattle looks like Rust and AnTT looks like Agda or Lean, but neither is, and habits from those give
wrong text. In the Rattle checkout (see [the toolchain page](docs/TOOLCHAIN.md)), read:

| To write | Read |
|---|---|
| Rattle code, contracts or proofs (`.rt`, `specs/`, `proofs/`) | `skills/rattle/SKILL.md`, then `rattle/docs/GUIDE.md` |
| AnTT definitions or proofs (`.antt`) | `skills/antt/SKILL.md` |
| A large or fast program | `skills/rattle/references/large.md` |

Check that `rattle/build/rattle` exists in the Rattle checkout. Building it takes hours.

The `verne` skill (`.claude/skills/verne/SKILL.md`) supplements those two for this repository:
where the shared libraries and tools are, the loop and the patterns that work here, and corrections
to the general skills. For proofs, [strategies/](strategies/README.md) says which move to make given what a trial says. Then read [the pitfalls page](docs/PITFALLS.md): the mistakes that have cost a rewrite or a build
cycle here, grouped by where they bite. Add one when it costs you a cycle.

## Before writing a utility

Look in [the crate index](crates/README.md) first: its groups list every library. Before proving a general lemma, search for it with `tools/python/lemmas.py` (by the symbols it states, such as `tools/python/lemmas.py take ++ get_or`). A utility that existed but wasn't found, or one that was misused, is a defect: file it with the `findability` label. Foundation libraries meet [docs/CRATES.md](docs/CRATES.md)'s foundation standard: docs written for agents, grouped by meaning, and tested beyond their proofs.

## Layout

Each crate under `crates/` has:

| Path | Contents |
|---|---|
| `src/` | Code and contracts, in `.rt` files |
| `specs/` | The AnTT definitions that contracts name. This is what a reader trusts. |
| `proofs/` | Proofs, loop invariants and measures |
| `lemmas/` | Proofs that other crates import |
| `BUILD.bazel` | A `rattle_library` or `rattle_binary`, and a `rattle_test` |

Every crate has a README that meets [docs/CRATES.md](docs/CRATES.md)'s baseline, which presubmit
checks; a foundation library meets its foundation standard too.

An edit reruns its crate's whole theorem check, so keep each crate small enough that an edit's proof
comes back while you wait: split a crate when an edit's reproof passes about 30 seconds
(`tools/python/crate_size.py --time CRATE`). Time follows the proofs' difficulty more than their length, but
lines are the cheap proxy: presubmit warns past 10,000 lines of code, specs and proofs (#143).

## The loop

1. Write the spec function in `specs/`, then the code and its contract.
2. Run and test before proving, with a `proved = False` target beside the proved one. Its name must
   end in `_unproved`: `tools/shell/presubmit.sh` refuses any other target that skips proofs.
3. `bazel run //crates/GROUP/NAME:NAME.dev` rechecks what changed and prints open goals. Give each loop
   its invariant first.
4. `bazel build //crates/GROUP/NAME` is the verdict. `bazel test //...` runs the tests.
5. Plant a bug for each claim and see the build refuse it (`tools/python/plant.py`).

## Rules

These are [the spec's rules for every layer](docs/SPEC.md#rules-for-every-layer), in short:

- Never get a pass by weakening a contract, strengthening a `requires`, or adding
  `proved = False`, `unproved` or `axioms` to a shipped target. If a goal stays open, say which and
  why on the issue.
- Code that handles Julia input never panics. Julia errors are values. Every library carries the strongest
  marks it can prove, `#![total]` and `#![never_panics]` at least ([ADR 0004](adr/0004-strongest-marks/README.md)).
- Recursion over input has an explicit depth bound.
- A spec is written to be read. The plain implementation follows it function by function, and a
  faster one takes the same contract text.
- At a boundary with the outside world (the OS, a gap in Rattle's std, a host runtime), prove to a
  proxy interface and reach the real system through one thin host, by inspection and aggressive tests
  ([ADR 0002](adr/0002-prove-to-a-proxy-at-the-boundary/README.md)). Don't stop the proof short of the
  edge, and don't wait on the outside fix.
- Where Rattle's exported surface is too thin (its `#[test]`, its lemma libraries, its std), build our own
  clean library over its machinery and program against that
  ([ADR 0003](adr/0003-build-our-own-surface/README.md)), not a workaround at each call site.
- New tests run on `testkit`'s runner, with checks named for their environment, and climb toward
  `prove_that!` where they can ([ADR 0005](adr/0005-test-environments/README.md)).
- Rattle is read-only for now: a gap that costs a cycle becomes a Rattle note, an `upstream-rattle`
  issue in the ready-to-file form ([ADR 0006](adr/0006-rattle-policy/README.md)).
- Specs prefer standard FP structures, unified locally with `facts`' stack; Haskell is the yardstick,
  not a task ([ADR 0007](adr/0007-fp-alignment-scope/README.md)).

## Terms

- The `.rt` language is **Rattle**, never "Rust", even where it looks like Rust. Rust's own crates and
  tools are Rust.
- A **Rattle note** is an `upstream-rattle` issue in [ADR 0006](adr/0006-rattle-policy/README.md)'s form.

## Decisions and Julia's bugs

- Decisions that shape the design are recorded in [`adr/`](adr/README.md). Read them before
  changing what they cover.
- A bug found in Julia itself gets an issue labelled `upstream-julia`, with a minimal reproduction,
  to report upstream later. Verne copies Julia's behaviour by default. It may fix a proven bug
  instead, under [ADR 0001](adr/0001-fix-proven-julia-bugs/README.md), which then gets a case file.

## Tracking work

GitHub issues are the plan. Each milestone has an epic issue with a task list, and each task is an
issue.

- The schedule order is the GitHub project "Verne schedule", apart from the "blocked by" links:
  take the next item from `tools/python/schedule.py list`, and add each new issue with `tools/python/schedule.py add N`.
- Pick up an issue by labelling it `status:in-progress`. Use `status:blocked` with a comment that
  names what it waits for.
- Work that turns up along the way becomes a new issue under the right milestone, linked from its
  epic. Don't keep plans in files.
- A milestone is delivered as one stack of small pull requests (`gh stack`), each of which builds
  and proves on its own and closes its issue.
- `tools/shell/presubmit.sh` must pass before a pull request is pushed or merged, since there is no CI
  (#6). A full run needs the reference Julia on the PATH and fails without it (the recipe is in its
  message). Run it as `tools/shell/presubmit_snapshot.sh [REV]`, which checks the commit in a sibling
  worktree with a warm Bazel cache, so the working tree stays free to edit while it runs (#794). Then
  `tools/shell/ship.sh` pushes, opens the PR (body from the commit) and squash-merges it, only if the
  stamp names HEAD; a stack ships through `gh stack` instead. `tools/shell/presubmit.sh --install-hook` makes `git push` refuse a commit that hasn't passed.
- In a stack, the full check runs on the top layer only, since it is slow. Between layers,
  `tools/shell/presubmit.sh --smoke BASE` (BASE being the layer below) builds and tests what depends on
  the change, and runs the quick checks. The stack merges once its top layer has passed, and the hook
  lets through any commit that the passed one stands on.
- A later milestone's epic is split into task issues when its turn comes.
- Milestones that add Julia features are `M1`, `M2` and so on. Milestones for tooling (test libraries,
  build, conformance infrastructure) are `T1`, `T2` and so on. Their order relative to each other is
  stated in the epics ("starts after ..."), never by renumbering.
