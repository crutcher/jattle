# Foundation libraries

The libraries and tools that other work stands on. Start here to find a utility before writing one: rebuilding something that already exists, or misusing it, is the failure this index is for. A library's README says what it gives, and its modules and items say the rest.

## Index

| Library | What it gives | Where | Docs |
|---|---|---|---|
| `normalize` | Identifiers' Unicode normalization, as Julia's (#73): `symbol_of`, the name Julia makes of a text (NFC with Julia's fold), with `nfd`, `nfc` and the NFC data generated from Julia's utf8proc, all proved against their specs. | `crates/util/normalize` | its README |
| `types` | Julia's types, Stage A (#25): a store that interns type nodes to handles, so that a store never holds two equal nodes (#354). Later: normalization, the subtype relation, the flags. | `crates/verne/types` | its README |
| `dispatch` | Method tables and dispatch (#640, M7): the entry a call runs, by Julia 1.14's rule; `NoMethod`; `Ambiguous`. | `crates/verne/dispatch` | its README |
| `show` | How values read in diagnostics: `Text` (a message built in pieces), `report` (to standard error), and `Show`, which any crate implements for its own types. | `crates/rattle/show` | its README |
| `testkit` | What a proved test needs: a linear failure recorder (`Recorder`) and a seeded generator (`Rng`). It re-exports `show`'s `Text` and `report`. | `crates/rattle/testkit` | its README |
| `check` | Property-based testing: a test case is a stream of choices that generators draw from, and failures shrink by shrinking the stream. Generators are values (`Gen`, with `words`, `edgy`, `pick`, `one_of`, `vec_of` and tuples), and promise what they give. | `crates/rattle/check` | its README |
| `nat_testing` | Generators for tests of `Nat` and the crates on it: `nats()` (the same mix as difftest's `gen_nat`) and `shifts()` (at most 400), as `check::Gen`s. difftest's tests check that the two mixes match. | `crates/math/nat/testing` | its `src/lib.rt` |
| `testfiles` and `rattle_files` | Reading files in tests: `rattle_files` (`bazel/files.bzl`) embeds files as a crate of byte constants (Rattle has no `include_bytes!`), and `testfiles` splits them into lines, words and blocks, as spans proved to lie in the text, and finds files by path. | `crates/rattle/testfiles`, `bazel/files.bzl` | its README |
| `corpus` | One runner for conformance corpora: pairs of a source and what it should give, checked by a `Checker`, with known differences that must still differ, and a summary. | `crates/rattle/corpus` | its README |
| `expect` | Matchers for tests, googletest-style: `verify_that!` (for `check` properties), `expect_that!` and `assert_that!`, over comparisons, combinators, containers, text, `Option`/`Result`, tuples and fields. Each matcher's result is proved to be its spec, and a failure says what was expected and found. | `crates/rattle/expect` | its README |
| `syntax_matchers` | `expect` for `syntax`: `lex` gives tokens with their text, matched by `tok`/`kind_is`/`text_is` and `tokens_are!`; `green_of` gives the parser's tree as Julia's green text, matched by `tree_is`, whose failure shows the smallest subtree that differs; kind and head names in Verne and Julia. The lexer's and parser's unit tests live there. | `crates/verne/syntax/matchers` | its README |
| `nat` | Naturals of any size, proved: arithmetic, bits, division, powers, roots, gcd, and text in a base. The magnitude under `BigInt` and `BigFloat`. | `crates/math/nat` | its README |
| `bigint` | Integers of any size: a sign and a `Nat`, with `ℤ` contracts that compose with Rattle's fixed-width integers. Arithmetic and comparison so far. | `crates/math/bigint` | its README |
| `bigfloat` | Julia's `BigFloat` with MPFR's semantics: a precision per value, Julia's five rounding modes, signed zeros, infinities and NaN, MPFR's exponent range; every result the exact value rounded (`specs.round_exact`). | `crates/math/bigfloat` | its README |
| `facts` | General AnTT facts that crates share: lists, ℕ (powers, gcd, division, ratios) and bits (counting ones, logic), and binary64 floats (`Floats`: what `odd` builds, a pattern's fields). Imported as `Rattle.facts.specs.Lemmas.*`. | `crates/rattle/facts` | its README |
| `nat` proof libraries | Lemmas about limb lists (`Limbs`), limbs as bits (`Bits`), digits (`Digits`) and rounding (`Round`). They stay here until a second crate works on limbs (#118). | `crates/math/nat/proofs` | file headers |
| `nat` lemmas | What other crates import from `nat`: widths (`Widths`) and IEEE's rounding of an integer and its float patterns (`Ieee`). Exported as `Rattle.nat.specs.Lemmas.*`. | `crates/math/nat/lemmas` | its README's Proofs section |
| `driver_unproved` | What the drivers that `tools/python/difftest.py` runs share: reading standard input, splitting lines and words, writing output, and hex numbers. Unproved, for development only. To move onto `Nat`'s proved text (#140). | `tests/driver` | its `src/lib.rt` |
| `lexer` lemmas | Lemmas about scanning, UTF-8, the token stack, and literal classes. Exported as `Rattle.lexer.specs.Lemmas.*`. | `crates/verne/lexer/lemmas` | file headers |
| `syntax` lemmas | Lemmas about the parser's token classes and its model of the stream. Exported as `Rattle.syntax.specs.Lemmas.*`. | `crates/verne/syntax/lemmas` | file headers |
| `ast` lemmas | Spines (`Spine`): `spine` takes an `Expr` apart into its head and arguments, `apply` puts it back, and each argument is smaller, so a pass recurses over arguments as a list (#348). Exported as `Rattle.ast.specs.Lemmas.*`. | `crates/verne/ast/lemmas` | file headers |
| `fuzz` | Long, time-budgeted runs with a corpus, using `check`'s stream and shrinker. | `crates/fuzz` (planned, #124) | — |
| `bench` | Timing Rattle code with a robust estimate and a baseline. | `crates/bench` (planned, #125) | — |
| `tools/python/goals.py` | Summarises a crate's open proof goals, with the facts each may use, and prints answer stubs. | `tools/` | `tools/README.md`, and its docstring |
| `tools/python/lemmas.py` | Finds lemmas by name or by the shape of what they state, across AnTT's, Rattle's and Verne's libraries, the widest-reaching first. | `tools/` | `tools/README.md`, and its docstring |
| `tools/python/mutants.py` | Mutation testing for proofs: which small changes to the code still prove. | `tools/` | `tools/README.md`, and its docstring |
| `tools/python/difftest.py` | Differential testing against Julia, with generated and shrunk cases. | `tools/` | `tools/README.md`, and its docstring |

Mistakes that libraries' users have made, and how to avoid them, are on [the pitfalls page](PITFALLS.md).

Before proving a general lemma, search for it: `tools/python/lemmas.py drop ∷ get_elem?` finds statements by the symbols they mention, across AnTT's libraries (`native.*`, `std.*`), Rattle's (`Rattle.core.specs.Lemmas.*` and the rest) and Verne's crates, and lists the shared ones first.

## The standard

Agents are the main readers, so the docs let them drill down: this index, then a library's README, then a module, then an item.

- **A library's README:**
  - a summary paragraph, with "use it when" and "not for";
  - a module map, one line per module;
  - quick examples;
  - how the library is tested;
  - "Pitfalls", which records misuse that has happened.
- **A module** starts with a header: one summary line, then its semantics.
- **An item:**
  - a one-line summary;
  - its semantics: what it promises, its contract in words, and its edge cases;
  - an example where use isn't obvious.
- **AnTT lemma libraries** follow the same shape: one file per concept (lists, arithmetic, bits, digits, limbs), a one-line comment per lemma, and documented rule sets.
- **Grouping is by meaning,** not by history or by the first user.
- **Testing:** a foundation library has tests of its own beyond its proofs, and mutation runs with tests (#117) with no unexplained survivors.
- **Findability and misuse are defects.** A utility that existed but wasn't found when it was needed, or one that was misused and needed several rewrites, gets an issue labelled `findability`. The fix goes into the docs, this index or the grouping, so that it doesn't happen again.
