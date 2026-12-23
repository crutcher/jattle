# Evidence that the specs already work as a semantics of Julia

For [RFC 11](../../rfcs/11-proofs-about-programs.md). 2026-12-23. Verne read at `1bde1a2`. Julia 1.14.0-rc1
(`31c5bbd0476`) and 1.13.5 (`f7631d18750`). Everything marked *measured* was run for this file.

**What a published semantics is for, first of all, is telling a reader when the implementation is wrong.**
Verne's specs have done that. This file has the two exhibits, and what they don't show.

## 1. The spec of `<:` as an oracle

**What it is.** `is_sub` (`crates/verne/types/specs/Atoms.antt:310`) decides `<:` for Stage A types: nominal
types, unions, tuples, `Vararg` and `Type{T}`, without `where`. It is proved sound and complete for set
inclusion, in a well-formed, declared store (`types/lemmas/Equal.antt:158`, `:163`). The Rattle code is proved
equal to it. So its answer is what `<:` *means*, not one more implementation's opinion.

**The script.** The Julia patches work (its folder is `julia-1.14-patches`, outside this repository) has a
40-line script, `tools/against-verne.jl`. It makes random pairs of types *of the shapes that #540 and #579 are
about*, or, in a second mode, #598. It asks Julia for `<:`, asks Verne's driver the same, and counts the two
ways to differ. The driver (`crates/verne/types/driver/BUILD.bazel`, `types_driver_unproved`) has unproved code
only to read the question and print the answer.

**Results** (*measured*: seeds 1 and 2, 20,000 pairs each, so 40,000 pairs a row; a "wrong" answer is one that
differs from Verne's):

| Julia | Pairs | Wrong `true` | Wrong `false` |
|---|---|---:|---:|
| 1.14.0-rc1 | tuples of unions and `Vararg`s | 145 | 487 |
| 1.14.0-rc1 | `Type{T}` against unions of kinds | 0 | 1,886 |
| rc1 with twelve local fixes (`9ed7cc5011`) | tuples of unions and `Vararg`s | 0 | 2 |
| The same | `Type{T}` against unions of kinds | 0 | 146 |

A wrong `true` is the serious one: `<:` says that a type is inside another when some value isn't. The rows equal
the numbers that the patches' notes had recorded. The fixes for #540, #579 and #598 are being reworked, so the
last two rows are about that build, not about a final fix. **These are not error rates.** The pairs are aimed at
three known bugs, so the first two rows find those bugs again, and the last two measure the fixes.

**What it found that nothing else had.**

- The first fix for [crutcher/verne#579](https://github.com/crutcher/verne/issues/579) was fast alone. With
  [#540](https://github.com/crutcher/verne/issues/540)'s fix, it ran for minutes on small types. The patches'
  own oracle, written for that bug, missed it. `against-verne.jl` found it (the bug's README, and the patches'
  `PROCESS.md`). What gave it away was the time a run took, not a wrong answer. So the credit goes to the
  questions asked, on types that need both fixes, more than to the proof.
- It also shows what is left: the fixes still give 148 wrong `false` answers on these pairs.

**A warning from the same work.** Verne's `difftest.py types` was first quoted as evidence for two of the fixes.
Unfixed rc1 passes it too, since its random types seldom reach the bugs. An oracle is only as good as the
questions put to it, and a check that the unfixed version passes is no evidence.

## 2. Every Julia bug found so far, and what found it

23 bugs carry the label `upstream-julia`, besides the tracker
([crutcher/verne#245](https://github.com/crutcher/verne/issues/245)), at 22:40 UTC on 2026-12-23. The issues say
how each was found, and the commits agree. The last two columns are *measured* for this file, with the patches'
19 reproducers and the examples of #951 and #961, except where they say otherwise. All 21 show the bug on rc1.

| Bug | What found it | rc1 | 1.13.5 |
|---|---|---|---|
| **The spec: what Julia should do, compared with what it does** | | | |
| #540 `<:` says `true` for tuples of unions that miss a value | The survey of Julia's `<:` against set inclusion, for the design of `is_sub` (#541) | bug | bug |
| #579 `<:` misses a `Vararg` split by length | The same survey | bug | bug |
| #598 `<:` isn't transitive for `Type{T}` in tuples | The same survey; filed while writing the spec of `Type{T}` (#562) | bug | right |
| #915 `<:` misses a subtype when a variable leaves scope | RFC 05's review, asking how to specify `where` | bug | right |
| **A conformance diff: the same input to both, outputs compared** | | | |
| #45 the lexer throws on a word before overlong UTF-8 | Running the lexer's spec against Julia on random bytes (#40) | fixed in 1.14 | not run |
| #47 a `'` after a string starts a character | The parser corpus (#22) | bug | bug |
| #370 a `'` after `x'ᵀ` starts a character | The corpora, rerun for the move to 1.14 (#366) | bug | right |
| #537 a file starting with `)` fails an assertion | Comparing syntax error reports (#533) | bug | right |
| #189 `parse(BigInt, "--5")` is 5 | Comparing `BigInt::from_text` with Julia | bug | bug |
| **Asking Julia what it does, to write it down** | | | |
| #773 a redefined type prints as raw world ages | Probes for functions and structs (#740) | bug | bug |
| #775 the error for a type with no constructors contradicts itself | The same | bug | bug |
| #776 a failed conversion names neither struct nor field; traces show `Core.TypeEgal` | The same | bug | first half only |
| #916 `convert`'s error shows `Core.TypeEgal` | RFC 06's comparison of versions | bug | right |
| #917 `x^n` rounds wrongly for a quarter of inputs on x86-64 | RFC 08's work on numerics | bug | bug |
| **Fixing the bugs above** | | | |
| #918 broadcasting with a type infers the wrong element type | Looking for siblings of #916 | bug | right |
| #926 `<:` ignores a bound between two variables | The witness check written for #915's fix | bug, by the issue | bug, by the issue |
| #930 a type parameter depends on whether the call was inferred | Fixing #918 | bug | right |
| #936 closures made in a loop return old values | Comparing 1.13.5 with rc1 | bug | right |
| #937 a labelled `break` that skips an assignment is ignored | The same | bug | no such syntax |
| #939 a macro that declares and assigns a global is rejected | The same | bug | right |
| #944 a method runs with type parameters that break its `where` clause | Working on #930 | bug | right |
| #951 a closure in the value of a labelled `break` fails | Fixing #937 | bug | no such syntax |
| #961 `continue` with a label fails in a macro, with the older lowerer | Fixing #951 | bug | no such syntax |

**By source:** the spec 4, a conformance diff 5, a probe 5, and the work on the fixes 9.

**Four were already known upstream.** A Julia developer had opened JuliaLang/julia#63478, which is #540, on
2026-09-28. #579 is "a known incompleteness, filed as feature requests" (JuliaLang/julia#54746,
JuliaLang/julia#64640). #917 was reported as JuliaLang/julia#56312, and closed without a fix.
JuliaLang/julia#64829, still open, fixes #930. For the others the issues name no report, though not every issue
says that one was looked for. **Nothing has been sent upstream yet** (#245).

## 3. What this shows, and what it doesn't

- **No Julia bug was found by a proof failing.** The tracker's first line says that "Verne's proofs, conformance
  runs and reviews" found them; the record has no case for the first. A proof is about Verne's code and Verne's
  spec, and Julia isn't in it.
- **The proofs still did two things.** They set the question: the plan was to prove `<:` sound, complete,
  reflexive and transitive (`docs/SPEC.md`), so the design began with a survey of where Julia's isn't, and that
  survey met three bugs, two of them known upstream. And they make the spec an oracle that can be trusted: when
  Julia and `is_sub` differ, no one has to ask whether `is_sub` has a bug, only whether set inclusion is what
  `<:` should mean. That was decided once (#541, ADR 0001).
- **The spec's four are the most serious.** All are wrong answers from `<:`, which decides dispatch. Of the
  four, #540 and #579 were known, and #598 and #915 were not, as far as the issues say. A diff shows that two
  answers differ. Calling Julia's the wrong one took a statement of what `<:` means.
- **Other projects report much the same** ([related-work.md](related-work.md)): writing the specification, and
  testing with it, found most of the bugs. The exceptions are proofs *about the language itself*. Proving type
  soundness found errors in WebAssembly's own definition, and work on Rust's found a soundness bug in Rust.
  Verne has one small theorem of that kind: the method `dispatch` runs is applicable (`dispatch-runs`,
  `dispatch/PROOFS.md`), for Stage A. #926 and #944 are Julia breaking the same rule for `where`, so carrying
  that theorem to `where` would be a proof that can find Julia bugs.
- **It works both ways.** The same comparison finds where Verne is wrong. Verne ran 1.14's labelled jumps to the
  wrong answer, and a person writing a page of documentation found it
  ([while-break-continue.md](while-break-continue.md)), not a test. At `1bde1a2` that is still so, by reading
  (`lower/specs/Reval.antt:391`, `:468-469`; `lower/specs/Lower.antt:444-448`): a jump's label and value aren't
  looked at.
- **It is still finding things.** Working out a proof rule for `while` for this RFC raised the question of what
  `break` in a loop's condition means. The answer showed a second case where Verne is wrong, and a new
  regression in Julia 1.14: a `continue` in an inner loop's iterator is a syntax error
  ([loop-conditions.md](loop-conditions.md)). Neither is filed or counted above.
- **Verne covers only part of the list.** The oracle stops at Stage A: #915, #926 and #944 are about `where`,
  which Verne's types don't have yet. #936, #937 and #951 are about closures, which Verne doesn't have either.
  Its specs found none of those but #915, and say nothing about them today. What they show is the need for a
  stated rule: #944 runs a method whose own `where` clause is false, and #936 changed an answer between two
  releases without notice.

## 4. How to run it again

`against-verne.jl DRIVER SEED COUNT [kinds]`, under the Julia to test. `DRIVER` is
`bazel-bin/crates/verne/types/driver/types_driver_unproved` after a build of that target. The script's own
comment still names the path from before the crates were regrouped (`crates/types/driver`).
