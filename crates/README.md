# crates: Verne's Rattle crates, by group

Every crate of Verne, sorted into the groups decided in
[#770](https://github.com/crutcher/verne/issues/770). The directories are still flat: this README is
the index of the groups until the layout follows them. Each crate's own README says what it offers
and how it is checked. Every container level of `crates/` has a README that links each crate inside
it; `tools/python/crate_docs.py` checks that.

The groups and their rules:

- **rattle:** generic Rattle tooling, useful to any Rattle project. No Julia or Verne specifics.
- **math:** exact arithmetic and the lemmas under it. The same rule: no Julia specifics.
- **util:** crates that aren't clearly Verne's, but aren't generic either. They stay here until there
  is more information to organise them by.
- **verne:** Julia's pipeline, the project's layers. Anything goes.

A group may depend on the groups listed before it, never on one after it. One edge breaks this
today: `normalize` uses `lexer`'s UTF-8 decoder. A generic UTF-8 crate would remove it (#770).

## rattle

| Crate | What it is |
|---|---|
| [testkit](testkit) | The bottom of the testing stack: a test's `Recorder` and a seeded `Rng`. |
| [check](check) | Property tests in Hypothesis's style: generators over a stream of choices, with shrinking. |
| [expect](expect) | googletest-style matchers for Rattle tests: `expect_that!`, `eq`, `elements_are!`. |
| [testfiles](testfiles) | Files a test reads, embedded through `bazel/files.bzl`'s `rattle_files`. |
| [corpus](corpus) | A conformance corpus: source files beside what each should give, run against a checker. |
| [facts](facts) | Lemmas about ℕ, bits, lists and binary64, proved once for every crate. |
| [show](show) | `Text` and `Show`, how values write themselves into failure messages. Its base 2–62 digit alphabet is Julia's, and is to move to util (#770). |

## math

| Crate | What it is |
|---|---|
| [nat](nat) | Natural numbers of any size, modelled as ℕ. Its text in a base follows Julia's `parse` and `string`, which are to move to util (#770). |
| [bigint](bigint) | Integers of any size, modelled as ℤ. Its divisions carry Julia's names (`div`, `fld`, `cld`), and its text Julia's `parse(BigInt, …)` rules, both to move out (#770). |
| [bigfloat](bigfloat) | MPFR's arbitrary-precision floats. Its `src/text.rt`, Julia's `tryparse(BigFloat, …)`, is to move to util (#770). |

## util

| Crate | What it is |
|---|---|
| [normalize](normalize) | Identifier normalization as JuliaSyntax does it: NFC from utf8proc's tables, then Julia's symbol fold. |

## verne

| Crate | What it is |
|---|---|
| [lexer](lexer) | Julia source to tokens, as JuliaSyntax's `Tokenize` cuts it. |
| [syntax](syntax) | Tokens to JuliaSyntax's lossless green tree. |
| [ast](ast) | The green tree to Julia's `Expr`. |
| [lower](lower) | `Expr` to lowered code, in JuliaLowering's order: desugaring, scopes, linearizing. |
| [ir](ir) | Lowered code: Julia's untyped `CodeInfo`, and the linear form lowering builds. |
| [base](base) | The values the interpreter holds, its exceptions and its outcomes. |
| [types](types) | Julia's types: the store of type nodes, subtyping, `typeof`, specificity. |
| [dispatch](dispatch) | Julia 1.14's method tables and multiple dispatch. |
| [eval](eval) | The interpreter: builtins, and running lowered code. |
| [cli](cli) | `verne FILE`: parse, lower and run a file, and report as `julia FILE` does. |
