# tools

The programs that build, check and track Verne, one directory per language, so that each language's
tools share their libraries and build setup. Each tool's docstring or header says how to run it; this
page says what each is for and when an agent reaches for it.

| Directory | What is there | Shared code | How it is checked |
|---|---|---|---|
| [`python/`](python) | most tools: the checks, generators, trackers and the difftest harness | `toolkit` (root, Julia, Rattle tables), `devout` (`.dev` output), `spec_lex`/`spec_parse`/`spec_tree`, `kinds`, `classes`; listed in `python/pyproject.toml` | `python3 -m unittest discover -s tools/python -p '*_test.py'` |
| [`julia/`](julia) | the generators that read Julia itself, and the difftest oracles (`julia/difftest/`) | `julia/difftest/oracle.jl` | `tools/python/generated.py --check` reruns the generators; the difftests run the oracles |
| [`shell/`](shell) | `presubmit.sh` (and `presubmit_snapshot.sh`, the same on a commit in a sibling worktree, #794), `worktree.sh` (a sibling worktree that builds and probes as the checkout does: its `user.bazelrc` and the reference Julia's override, #794), `julia_probe.sh`, `compare_julia.sh` (a program through Julia and verne, outputs compared as the conformance reports compare them, #794), `ship.sh` (push, PR and squash-merge of a branch whose HEAD passed presubmit, #794), `probe.sh` (a probe under a 1 GB memory cap), `handoff.sh` (puts PRs into Handoff: the label and the project's Status, FLOW.md), `guard_restore.sh` (a Claude Code hook, registered in `.claude/settings.json`: refuses `git checkout -- PATH` and `git restore PATH` over uncommitted changes, #794), `spec_check.sh` | | the presubmit runs them |
| [`typescript/`](typescript) | the tools moving from Python, run by Bun (#829): `split_default` so far; [its README](typescript/README.md) is the convention | `typescript/lib/` | `cd tools/typescript && bun run test` |

`tools/reference_julia` names the one Julia version every tool uses. Every tool runs from the
repository's root. **A new tool** goes in its language's directory, with a test beside it, and a row
on this page under what it is for. In Python, a module that two tools import goes in `pyproject.toml`'s
`libraries`, and so does one that a third would. `tools/shell/presubmit.sh` runs every directory's
tests among its static checks (`--static`, about ten seconds).

## Checking a change

| Tool | What it is for |
|---|---|
| `bazel` | The Bazel gate: bazelisk runs it in place of Bazel, and it lets two builds (`build`, `test`, `run`, ...) run at once on the machine, across every checkout and agent, queueing the rest on `flock` slots in `~/.cache/verne/bazel-slots`. Other commands pass straight through. `VERNE_BAZEL_SLOTS` changes the count. |
| `shell/bazel_slots.sh` | The Bazel gate's machine-wide slot count (`tools/bazel` reads `~/.cache/verne/bazel-slots/slots`, re-read while a build waits): `show`, `set N`, and `govern`, which raises the count one slot at a time while every slot is busy and memory in use is under 50%, and backs off one slot per check at 75% or more. |
| `shell/handoff.sh` | Puts PRs into Handoff (FLOW.md#handoff): the `handoff` label, and Status Handoff in the schedule project, adding the PR to it first. An agent runs it on its own PRs before reporting its work done. |
| `shell/probe.sh` | Runs a probe under a memory cap (`--mem SIZE`, 1 GB by default), as a cgroup's `MemoryMax`, so a probe of a limit can't take the machine's memory: the kernel kills the probe alone (exit 137). Use it for every probe through `verne` or a driver that pushes a depth or a size. |
| `shell/stop.sh` | Stops processes by exact name (`stop.sh julia`), or by command line (`stop.sh -f PATTERN`), never the shell that asks: `pkill -f` killed its own shell nine times (spill 013). Use it in place of `pkill`. |
| `presubmit.sh` | The check that stands in for CI. Run it before a pull request is pushed or merged: everything builds and proves, the tests pass, the tools' tests pass, the known mutants are still mutants, and the differential tests agree with Julia. `--smoke [BASE]` checks only what depends on the changes since `BASE`, for the layers below the top of a stack. `--static` runs only the static checks, READMEs, ledgers, the tools' tests, the spec tools, ADR cases and generated files, in about ten seconds with no Bazel, before committing too; the full run does them first, before the build, so they fail early. |
| `split_default_arms.py` | Reshapes positional default-arm proofs when a data type gains a constructor at its end (a new `Value` or `Exception` variant): each `elim …in_default….is [ … ]`'s last alternative `inr^k x ↦ rhs` split into `inr^(k-1) (inr (inl x)) ↦ rhs` and `inr^(k+1) x ↦ rhs`, layout kept. Run it, then the trials, which name any arm that needs a hand fix (#740). |
| `plant.py` | Plants bugs safely (#650): each plant's edits put in, its check run (caught when it fails, or matches `caught_if`), and the files restored from copies and compared byte for byte. One run at a time (`build/plant.lock`); restores on SIGINT and SIGTERM, and `--restore` after a `kill -9`. Inline (`--file F --old A --new B -- CMD`) or from a JSON file of plants. |
| `typescript/src/split_default.ts` | Splits the default case of answers by branch when a type gains constructors (#656): in each `elim …in_default….is [ … ]`, the last alternative `inr^k d ↦ rhs` becomes `inr^k (inl d) ↦ rhs` and `inr^(k+1) d ↦ rhs`. `--name` limits it to one fact's lists, `--times` to several new constructors; another shape is an error that names the line. |
| `typescript/src/adr_refs.ts` | Checks that every path an ADR names under `tools/`, `crates/`, `bazel/` or `tests/` exists, so an ADR's reference to its enforcing machinery is kept current when the machinery moves (adr/README.md). Presubmit runs it. |
| `typescript/src/check_names.ts` | Checks that no tracked doc or source names one of `expect`'s checks without its environment qualifier (`expect_that!` for `expect_that_pure!`/`expect_that_io!`, and so on); a line that names googletest is exempt. Presubmit runs it (#980; ported from Python, #829). |
| `typescript/src/checks.ts` | `expect`'s checks in one table (name, verb, kind, rung), for `ladder.ts` and `check_names.ts`; its test holds the table to `expect`'s `#[macro_export]` macros, so a new check can't silently count as no rung (#1117). |
| `typescript/src/copies.ts` | Copies kept in step (#1114): a file whose header says `//! copy-of: PATH` matches that file line for line past their headers (comments and `use` lines may differ). Run by presubmit. |
| `typescript/src/crate_tests.ts` | Every crate has tests (#1189): its own `#[test]`s with a `rattle_test`, or a package dedicated to them (`NAME/tests`, `NAME/laws`, `HOMES`); a test package is tests. `PENDING` lists the crates without, and only shrinks. Run by presubmit. |
| `typescript/src/limits.ts` | Every proved crate limits what its functions may do (#950): a `specs/Allows.antt` whose crate-wide row is a bound (`no_more` … `allocations`), with `unrestricted` only for its `#[cfg(test)]` modules and the hosts in `HOSTS`. Run by presubmit. |
| `typescript/src/ladder.ts` | The test ladder's and the marks' tool (#977, #1021): `order` lists the crates bottom-up from their Bazel deps, what blocks more first in each layer; `rungs` counts each crate's checks by rung and its runner bodies strict and partial (and warns of a strict body with no check); `prove-up FILE...` tries runner checks as `prove_that!`; `fix-imports`; and the rewriting passes of `ladder_passes.ts`, each driven by the build, keeping every check and every literal line and restoring on any failure: `unmark-panics`, `unmark-partial [--lib]`, `strict`, `split`, and `chase PASS`, which runs one over every crate in `order`'s order: after a feature breaks totality along the spine, chase it back up. |
| `julia_probe.sh` | Runs the reference Julia (`reference_julia`) from anywhere, checking its version first (#656): outside this repository, juliaup's default `julia` is another version, whose messages differ. Arguments go to `julia`. |
| `mutants.py` | Mutation testing for proofs: small changes to a crate's code, each built and tested, to show that the contracts refuse a wrong body. `tools/python/mutants.py NAME` mutates every file of `crates/NAME/src`; known equivalent mutants are listed in `tests/mutants/NAME.txt`. |
| `binary_check.py` | Runs the built `verne` on the conformance programs as `verne FILE` (#313), one through `./sub/..//FILE`, and two with the work directory as `HOME`; the file is named by its absolute path, and as `~/FILE` on the frame and warning lines at home (#487): a syntax error's whole stderr is its `.err`, and a run's stdout, warnings, status line and exit status are its `.out`'s. `cli::session` is proved to give the effects; this checks that the binary's `main` performs them. Presubmit runs it. |
| `toolkit.py` | The tools' shared plumbing (#138): `ROOT`, `JULIA`, `reference_julia()`, `julia_version()`, `have_reference_julia()`, `rattle_enum` / `rattle_variants` (a `pub enum`'s variants from Rattle source), and `first_difference(a, b)`. `spec_project()`, `antt_binary()` and `antt_nf(lines, names)`: normal forms in spec_check.sh's standalone project, with the project locked so that concurrent runs queue. A tool imports what it needs (`from toolkit import ROOT`), in place of its own copy. |
| `adr_cases.py` | ADR 0001's fixed cases in one list (#142): each case's write-up, issue, and the places that encode it (spec tools, difftest generators, conformance and crate tests). `--check` (presubmit) checks each write-up exists (in `variants/`), the index's table (`variants/README.md`) is the list (`--table` prints it), and each place cites its case. |
| `fix_dev.py` | Applies the mechanical fixes a crate's `.dev` output names, and reruns until none is left: the imports AnTT's errors ask for (spill 002: 115 build cycles), and definitions used above where they are declared, moved above their first use (spill 031: about 30). `tools/python/fix_dev.py //crates/X:X [--only P] [--dry-run]`, or `--from OUTPUT` for a saved output. |
| `generated.py` | The generated files (#141): each generator, its outputs, and what it needs; `--check` reruns each one that can run here (the Julia ones under the reference Julia only) and reports an output that differs from the checked-in file, leaving the tree as it was. `answer_unfolded.py` is listed, not rerun. Presubmit runs the check. |
| `proof_ledger.py` | The proof ledgers (#369): each crate's `PROOFS.md` and `docs/PROOFS.md`, one row per claim with its status (`proved: `NAME``, `checked: `NAME``, `composed`, `open: #N`) and what it rests on. It checks that every named function, theorem, test or difftest operation exists and every id is unique and resolves, and prints each claim's transitive status, the weakest under it; `--claim ID` prints one claim's tree; `--missing` lists the public contracts (`pub fn` with an `ensures`) no row cites, and `--since REF` only those added since a revision. Presubmit runs it, and warns of the new uncited contracts against `origin/main`. `docs/PROOFS.md` is the stack's ledger, over SPEC.md's layers. |
| `jtree.py` | Julia syntax trees as data (#746, #747): `Node` and `Leaf`, read from and written to JuliaSyntax's `SyntaxNode` S-expression, one node on each line, with each leaf's kind (`x::Identifier`) when known, the form `tests/conformance/tools/tree.jl` writes. Every conformance `.tree` file reads and writes back byte for byte. The shared form for the generators' trees. `source(tree, draw)` prints a tree as Julia source with a drawn layout (spaces, needless brackets), bracketing where precedence needs it (#748); templates follow (#749). |
| `jtree_check.py` | The printer's round trip against Julia (#748): random trees over the program generators' forms, printed with drawn layout, parsed by JuliaSyntax (`tools/julia/jtree_parse.jl`), and each must read back as the tree printed, leaf kinds and all. Presubmit runs 5000. `tools/python/jtree_check.py --count 20000 --seed 7`. |
| `difftest.py` | Differential testing against Julia: generated operations go through a crate's driver and through Julia, and must agree. A driver's `refused` agrees with any answer, as a refusal is never a wrong answer (#5), and the summary counts them. Its generators draw from a choice stream, as `check` does, and a failing case shrinks. The driver runs 200 cases at a time; a chunk past `--timeout` (60 s) is rerun case by case, and a case past `--case-timeout` (10 s) is reported too slow, with its stream, and fails the run (#622). `tools/python/difftest.py nat --fuzz 20000`. |

## Writing proofs

| Tool | What it is for |
|---|---|
| `crate_docs.py` | Checks each crate's README against `docs/CRATES.md`'s baseline for its kind (library, test package, binary): the title, and the sections it requires; and that every container level of `crates/` has a README linking what it holds (#770). Presubmit runs it. |
| `crate_dirs.py` | Where each crate is (#778): `crate_dirs()`, `crate_path(NAME)`, `crate_dir(NAME)` and `label(NAME)` in Python, `crate_dirs.py NAME` in shell and Julia. Every tool finds crates through it, so that moving a crate between groups (`rattle/`, `math/`, `util/`, `verne/`) needs no tool to change; `crate_dirs_test.py` fails if a tool writes a `crates/NAME` path itself. |
| `move_crates.py` | Moves crates into a group's directory (#778): `move_crates.py GROUP NAME...` does the `git mv`, rewrites every `crates/NAME` path and label in the tracked text files, and recomputes the relative Markdown links whose file or target moved. Module names follow Bazel targets, so no proof changes. |
| `group_check.py` | The crate groups' rules (#770, #778): a crate depends only on its own group or an earlier one (rattle, math, util, verne), and a `rattle` or `math` crate's files don't mention Julia or Verne. A crate's group is its directory, or its section of `crates/README.md` while it is flat. Known breaks are listed in `group_check_exceptions.txt`, each with the layer of #778 that removes it; an unlisted break fails, and so does a listed one that no longer breaks. Presubmit runs it. |
| `crate_size.py` | Lines of code, specs and proofs per crate, largest first, with a warning past the budget (presubmit runs it); `--time CRATE` times an edit's reproof. AGENTS.md's rule on splitting crates rests on it (#143). |
| `lemmas.py` | Finds lemmas by name or by the symbols they state, across AnTT's, Rattle's and Verne's libraries, the widest-reaching first. Run it before proving a general lemma. |
| `goals.py` | Summarises a crate's open proof goals, with the facts each may use, and prints answer stubs. |
| `devout.py` | A crate's `.dev` output, parsed (#138): `run(target, only)`, and `parse(text)`, its open goals with their facts, and its other errors. `goals.py` and `answer_unfolded.py` read it. |
| `answer_unfolded.py` | Writes answers for goals that only need a spec's definition opened (`--crate`, `lexer` by default). |
| `spec_check.sh` | Checks `crates/verne/lexer`'s and `crates/verne/syntax`'s specs and lemmas with AnTT alone, without the Rattle compiler: faster, while writing specs. |

## The syntax crate's specs against Julia

| Tool | What it is for |
|---|---|
| `spec_lex.py`, `spec_parse.py` | Compare the lexer's and parser's specs, evaluated by AnTT, with Julia's own lexer and parser. |
| `spec_tree.py` | Checks that the green trees Julia's parser gives are well formed by `specs/Tree.antt`. |
| `classes.py`, `kinds.py` | Generate `specs/Classes.antt` (token kind classes, from JuliaSyntax) and the numbering of token kinds from `enum Kind`. |
| `unicode_tables.jl` | Writes `specs/Unicode.antt`: the classes of non-ASCII characters that Julia's lexer uses, as sorted ranges of code points, taken from Julia's own functions. |
| `nfc_tables.jl` | Writes `crates/util/normalize/src/tables.rt`: the data NFC needs (combining classes, canonical decompositions, compositions), from Julia's own utf8proc, each table checked against `Base.Unicode.normalize` on every code point (#524); and `src/samples.rt`, test inputs with Julia's NFC (#526). Run it under the reference Julia. |
| `builtin_types.jl` | Writes `crates/verne/types/src/builtins.rt`: Julia's builtin nominal types for M6 (#25), each with its name, supertype, flags and size as Julia declares them. Run it under the reference Julia. |
| `base_names.jl` | Writes `crates/verne/eval/src/base_names.rt` and `crates/verne/eval/specs/BaseNames.antt`: the names Base and Core export (`names(Base)`, `names(Core)`), which Verne refuses rather than calls undefined when it doesn't model them (#513). Run it under the reference Julia, after a bump of `reference_julia`. It stops if the names' bytes outgrow the 10000 that `types` can hold. |

## Tracking work

| Tool | What it is for |
|---|---|
| `dashboard_data.py` | Writes the progress tracker's data (issues, milestones and their work areas, the graph of open work, each open issue's schedule rank and iteration, and the iterations themselves in `iterations.json`) from GitHub and the local build, for the tracker artifact. |
| `schedule.py` | The schedule order of the open issues: a rough plan of what comes next, kept in the GitHub project "Verne schedule" (https://github.com/users/crutcher/projects/4), separate from the "blocked by" links. The maintainer reorders it by dragging items in the project. `list` prints the open issues in that order (rank, number, title, iteration), `json` gives the same as JSON, `add N` puts a newly filed issue last, `move N --after M` (or `--first`) moves one, and `sync` renumbers the Rank field to follow a drag. `sync` (and `add` and `move`) also derive each open issue's two-week Iteration from the order: tasks are walked in order, and each takes the earliest iteration that has room (`--per-iteration N`, 8 by default) and is later than the iterations of its open blockers; an epic takes no room and goes in the iteration of its milestone's last open task, or with none, the first one after its blockers. It adds iterations to the field when the issues need more. `check` resolves the repository, project and fields it names, exit 1 if one is missing, 2 if GitHub can't be asked; the presubmit's static checks run it (spill 041). It also runs the work queue ([docs/PLANNING.md](../docs/PLANNING.md#the-work-queue)): `claim N --agent REF --branch B [--layers TEXT] [--session URL]` sets Status In progress and the Agent field, and posts the claim comment (the session URL defaults to `$CLAUDE_SESSION_URL`; it refuses an item another session holds without `--force`); `review N` marks its PR up (Status In review); `release N [--reason TEXT]` gives it back (Agent cleared, Status Ready). `next [--kind K]` takes the first Ready item by rank, skipping blocked, claimed, `decision`, upstream-report and log items. Status options are found by name, case-insensitively, so today's Todo / In Progress / Done work (Todo is Backlog): until Ready and In review exist, `next` takes the first unclaimed item that can start, and the `status:in-progress` and `status:ready-for-review` labels are kept in step. An epic is an issue of type Epic, or with no type, labelled `epic`. `setup` creates the Agent field if it is missing and names the Status options still to add. `audit` lists open issues not in the project, issues with no Kind, epics with no open task, issues placed before a blocker, claims idle for 48 hours (counting activity on PRs that close them), Ready items that are blocked or await a `decision`, In review items with no open closing PR, and closed items not Done or open ones that are. Tests: `schedule_test.py`. |
| `trajectory.py` | The forward trajectory for the trajectory console (#1327; [docs/PLANNING.md](../docs/PLANNING.md)), as one JSON file: the ranked queue, apart from upstream reports, logs and layers shown under their parent, each with its state, layer sub-issues and forecast date range; the close rate, as completed issues a day that waited at least a day, with its quartiles; plan steps from #1340; milestones; `schedule.py audit`'s checks; and the domain view: each domain of the `Domain map` issue with its layers done, scheduled (Now, Next and the two after), pending and unplanned, and its chunks (planned stacks) by area with their merged PRs and layer sub-issues. Run at plan steps only; the page is [trajectory/](trajectory/README.md). Tests: `trajectory_test.py`. |

## Pitfalls

- **`presubmit.sh` refuses a dirty tree** and any target that skips proofs unless its name ends in
  `_unproved`.
- **`mutants.py` edits the source in place** and restores it after each build, and on Ctrl-C. Don't
  edit the crate while it runs, and run two at once only in separate worktrees.
- **The schedule's truth is the project's dragged order, not the Rank field.** Dragging an item
  doesn't change its Rank; `schedule.py list` reads the dragged order, and `schedule.py sync` brings
  Rank back into step (the tracker refresh runs it first). A view sorted by Rank can't be dragged.
- **Iterations are derived; don't set them by hand.** `sync` overwrites an Iteration set in the
  project. To move an issue to another iteration, drag it. A blocker later in the order can't push an
  issue back, so an issue ranked above what it waits on lands before it: `sync` prints each such pair
  ("placed before its blocker"), and the tracker draws its arrow in red. A blocker that is closed or
  outside the project (#246, #39) is ignored.
- **Adding iterations replaces the field's configuration.** `updateProjectV2Field` takes the whole
  list of iterations; `sync` sends each existing one with its `id`, which keeps the issues in it.
  An iteration sent without its id would get a new one, and its issues would lose their iteration.
  If GitHub refuses, `sync` puts the overflow in the last iteration and names it.
- **`schedule.py` makes one GitHub call per change,** and waits a second after each. It writes an
  issue's Rank or Iteration only when it changes, but a reshuffle near the top of the order can move
  many issues' iterations at once. A burst can still hit GitHub's secondary rate limit; wait a few
  minutes and run `sync` again, which picks up where it stopped.
- **The project's Status options are edited in the web UI only.** `updateProjectV2Field` replaces a
  single-select field's options and can reset every item's Status, so `schedule.py` never edits them:
  it looks them up by name and works with whichever exist.
- **`difftest.py` needs the reference Julia** (`juliaup`, the version in `presubmit.sh`); presubmit
  skips it otherwise.
- **`difftest.py` stops a case that Julia doesn't finish in `DIFFTEST_PATIENCE` seconds** (300 by
  default) and names it, since Julia runs a program with no fuel. Such a case is usually a
  generator's bug: a program that never ends.
