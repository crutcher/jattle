# Style

How Verne's code, proofs, tests, tools and prose are written. How a change lands is
[CONTRIBUTING.md](CONTRIBUTING.md); the rules the code must meet are [AGENTS.md](AGENTS.md).
Where a rule has a canonical home (an ADR, docs/CRATES.md, a skill), this page names it and doesn't
restate it.

## Names and terms

- The `.rt` language is **Rattle**, never "Rust". Rust's own crates and tools are Rust.
- **Crates:** `snake_case`.
  - A crate's testing subcrate is `NAME_testing` in `NAME/testing/`.
  - Its tests, when they need a package of their own, are in `NAME/tests/`, and its laws in
    `NAME/laws/`.
  - A target that skips proofs ends in `_unproved` (presubmit refuses any other).
- **Functions and spec definitions:** `snake_case`, and a spec function shares its code function's
  name (`stdout_of` and `pr.stdout_of`).
- **Ledger claims:** `CRATE.claim` in kebab case (`testkit.log-ended`). A crate's marks are its
  `CRATE.marks` row.
- **Check macros:** `<verb>_<kind>_<qualifier>!`.
  - Verbs and kinds follow googletest-rust (`verify`, `expect`, `assert`; `that`, `true`, `fails`).
  - The qualifier names the environment: `_pure`, `_why`, `_io`, `_panics`. `prove_*!` takes none.
  - A macro whose forms give different guarantees gets one name per form.
  - The list is `tools/typescript/src/checks.ts`, held to `expect`'s exports.
- **Tests:** named as a sentence about what holds (`a_note_is_context_not_a_failure`,
  `dispatches_as_julia`), not after the function under test.
- **Issues** are cited as `(#N)` in comments, docs and commit subjects, where they explain why.

## Rattle

The `rattle` and `verne` skills cover the language and this repository's patterns, and
[docs/PITFALLS.md](docs/PITFALLS.md) the traps. As a matter of style:

- **Marks:** every library starts `#![total]` and `#![never_panics]`
  ([ADR 0004](adr/0004-strongest-marks/README.md)).
  - `#[partial]` marks only what can't yet be shown to end, and says why in a comment where the
    reason isn't obvious.
  - A strengthened mark or contract becomes a ledger claim, so that proofs further up can rest on it.
- **Contracts** state the whole result: each case of the result and of the new state, in the words
  of a spec function. A contract that proves but says less than the code does is a defect.
- **Specs are written to be read:** one definition per idea, named for what it means, with
  standard FP structures where they fit ([ADR 0007](adr/0007-fp-alignment-scope/README.md)). The
  plain code follows the spec function by function.
- **Errors are values:** code that handles Julia input never panics, and recursion over input has an
  explicit depth bound.
- **Simple forms that prove:** `for` loops, `match` with plain arms, indices, and `&mut` parameters.
  Avoid iterator chains, closures that capture `&mut`, and `dyn`, which are hard to prove things
  about.
- **Doc comments:**
  - `///` says what a function gives, in a sentence, and names its spec in parentheses
    (`/// What a trace wrote to stdout, appended to \`out\` (\`pr.stdout_of\`).`).
  - `//!` opens each module: what it holds, and the issue that shaped it.
- **One copy:** a helper that two crates need lives in one library. A copy that has to exist (a
  crate's tests can't use its own testing subcrate) says `//! copy-of: PATH`, and presubmit holds it
  to its source.

## AnTT

- Imports and the `mod` line go in the file's header, above every definition.
- Spec definitions are `abbrev pub`, so that clauses can name them and tactics can see inside.
- Name lemmas apart from functions: a `pub` lemma with a function's name counts as its answer.
- Answer only what the tactic leaves, one goal at a time, with the facts named as the build prints
  them.
- A new proof file is listed in `proofs/Lib.antt` (`pub mod NAME`; PITFALLS has why).
- [strategies/](strategies/README.md) says which move to make given what a trial says.

## Tests

[ADR 0005](adr/0005-test-environments/README.md) is canonical: tests run in environments, and climb
a ladder toward proof.

- A test runs on `testkit`'s runner:
  `Env::new().check(|log: &mut Log, rng: &mut Rng| -> Result<(), Failure> total_if { ⊤ } { … }).finish()`,
  with the parameters typed.
  - The strict body (`check`) can't print, panic or fail to end.
  - `check_partial` is for checks that can't yet be shown to end. A test with both kinds joins them:
    `.check(…).and(Env::new().check_partial(…)).finish()`.
  - No strict body is left without a check (`ladder.ts rungs` warns of one).
- **Checks:** `verify_that_pure!(x, m)?` ends the body on a failure, and its spec is a fact after
  it. `expect_that_pure!(log, x, m)` goes on. Prefer the strongest rung a check can take: `prove_*!`
  where the build can prove it.
- **Compare whole values:** whole exceptions, messages included, rather than their kind alone.
- **Context:** `log.note(label, &value)` adds context on a failure, never a failure made on purpose.
- **Expected text:** byte for byte, as Julia gives it. Line numbers come from `line!()` on the line
  of the check, never typed in.
- **Property tests** use `check`: `check_all_pure!` for several properties at one config, or
  `check_pure` for one, in a runner's body. A property gets a matching proof where one can be made.

## Tools

- **New tools are TypeScript, run by Bun** (#829), in `tools/typescript/src`.
  - Each `NAME.ts` has its tests in `NAME.test.ts`, and `bun run test` type-checks
    (`strict`) and runs them all.
  - Each tool opens with a doc comment: what it is for, its issue, and its usage lines.
  - The Python tools in `tools/python` are being ported. Don't add new ones.
- **Tools that rewrite source** are driven by the build and check themselves:
  - every check is kept exactly once, and every line of a multi-line literal is unchanged;
  - the files are restored on any failure;
  - each bug found in one becomes a test case (`ladder_passes.ts` is the model).
- **Every tool is indexed** in [tools/README.md](tools/README.md), and a presubmit check is run
  from `tools/shell/presubmit.sh` with a message that says what to do.
- Scratch scripts stay in the scratch directory. A move that recurs becomes a tested tool.

## Prose

This covers docs, READMEs, issues, comments and commit messages. Agents are the main readers, so
write for a reader who arrives cold and has to act on what they read.

- **Plain, short sentences.** Lead with the point. Say what is true now, not the story of how it
  came about (history belongs in the commit log and on issues).
- **Concrete:** name the file, function, command or issue. A claim of what was checked says how it
  was checked.
- **Say what isn't done:** what is unproved, what stays partial, and which goal is open and why.
  Don't round up.
- **One home per rule:** state a rule once in its canonical place (an ADR, AGENTS.md,
  docs/CRATES.md, docs/META_CYCLE.md, docs/PITFALLS.md) and link to it elsewhere.
- **ADRs:** a decision's text is frozen once accepted, but its references to tools, libraries and
  lists are kept current (`adr_refs.ts` checks the paths).
- **READMEs** meet [docs/CRATES.md](docs/CRATES.md)'s baseline: what the crate is for, when to use
  it, what it offers, how it is checked, and its pitfalls.
- **Tables** for surfaces and lookups; lists for steps; code blocks for anything to copy.

## Commits and pull requests

```
AREA: what changed, in a phrase (#ISSUE)

Why: the problem or the rule that called for it, and what the change does about it, in a short
paragraph or a list.

Checked: what was built, proved and tested, and which presubmit checks ran.

Co-Authored-By: …
```

- **AREA** is the crate, tool or doc the change is in (`testkit`, `tools`, `PITFALLS`), or the
  activity (`parsimony`).
- **One commit per layer.** The PR's title is the commit's subject, and its body is the commit's
  message. A squash merge adds `(#PR)` to the subject.
- **Never on `main`:** every commit is made on a branch (see [CONTRIBUTING.md](CONTRIBUTING.md#2-work-on-a-branch-never-on-main)).
