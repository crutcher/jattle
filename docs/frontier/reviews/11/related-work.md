# Related work: what "a published semantics" has meant for other languages

For [RFC 11](../../rfcs/11-proofs-about-programs.md). Researched 2026-12-23.

**How it was made.** Six research agents, one for each group of projects, went through papers, repositories and
standards pages. The claims that carry the argument were then checked again at the source: those have a ✓. The
rest were read once. "Not found" means that a search didn't find it, not that it doesn't exist. Numbers in
brackets are [Sources](#sources).

**Six questions for each project:** what was specified, and what was left out; in what formalism; how people who
don't use that formalism read it; how it was tested against real implementations; how it follows new versions;
and what came of it.

## The answer in short

1. **No project found has a proof assistant's file, or a K definition, as its language's official definition.**
   CakeML comes closest, for a language that its authors own.
2. **What did become part of a language's process** took one of three routes:
   - it *generates* the readable document (SpecTec for WebAssembly);
   - it *reads* the document that was already official (ESMeta for JavaScript);
   - it is an executable model that the standards body's own people maintain (Sail for RISC-V, EELS for
     Ethereum).
3. **Staleness ends more of these than error does.** Most semantics written by hand from outside stayed at the
   version they were written for. Wasmtime dropped its proved oracle in November 2026: it was out of date, had
   found nothing for a very long time, and needed OCaml, which was breaking CI ✓ [W9].
4. **Bugs came from writing the specification and from testing with it.** Proofs found bugs when the theorem was
   about the language itself, such as type soundness for WebAssembly ✓ [W4].
5. **Julia has no semantics of the whole language.** In 2020, one of its creators wrote that a specification
   written by someone else could be made official, if Julia's developers approve it, and for one release only if
   nobody keeps it up to date ✓ [J11].
6. **Verne is unusual in one way.** Its spec is tied by proof to a program that runs, and that program is
   compared with Julia. Most projects have the proof or the comparison.

## Side by side

| Project | Specified in | Its standing | Read by others as | Tested by | Now |
|---|---|---|---|---|---|
| WebAssembly 3.0 | Prose and formal rules, generated from SpecTec | **The standard** | Web page, PDF | The standard's suite; two engines per feature | Active |
| WasmCert, WasmRef | Isabelle, Coq | WasmCert is cited by the standard | Papers | The same suite; fuzzing Wasmtime until 2026 | Active, behind the standard |
| JSCert | Coq | Research | The paper | 1,796 of 2,782 core tests | Stopped at ES5 |
| KJS | K | Research | The paper | All 2,782 core tests | Stopped in 2015 |
| ESMeta | Extracted from ECMA-262's prose | **In the standard's CI** | The standard itself | 18,064 tests (ES2019) | Active |
| KEVM | K | Proposed as official | The Jello Paper, generated | Ethereum's suites | Active; the page is stale |
| EELS | Python | The Ethereum Foundation's own | Python, web pages | Ethereum's suites | Active |
| CakeML | HOL4 | Its own language | HOL, papers | Proof, down to machine code | Active |
| CompCert C | Coq | A product's input language | A manual chapter; an interpreter | GCC's tests, Csmith | Active |
| Standard ML | A book | **The definition** | The book | — | Frozen since 1997 |
| Cerberus (C) | Lem | Shaped an ISO technical specification | A web explorer | 948 of 974 GCC tests | Active |
| RISC-V in Sail | Sail | **Official formal specification** | The manual (prose) | Its results are the compliance tests' answers | Active |
| Arm ASL | ASL | **The manual's own code** | The manual | Over 11,000 test programs | Active |
| Rust | English, MiniRust, a-mir-formality | The Reference; others are candidates | Web pages | MiniRust: test programs translated to it | Active |
| Python (PySem) | Lean 4 | Research, December 2026 | — | 1,200 of 1,730 programs agree | New |
| R (CoqR) | Coq | Research | The source, beside R's C | 6,370 of 20,976 tests pass | Stopped by 2022 |
| Lua | PLT Redex | Research | The paper | 9 of 25 test files | Stopped by 2022 |
| Julia `<:` | Rules on paper, Julia code | Research | The paper | 7.6 million logged queries | Stopped at 0.6.2 |
| **Verne** | AnTT, tied by proof to Rattle code | Its own implementation's | **Nothing yet** | Conformance programs, difftests | Active |

## WebAssembly

**The standard** [W1–W3]
- *What:* syntax, validation, execution. Rules and prose say the same thing twice, and both are official.
- *Formalism:* typing rules and small-step rules on paper, and a separate reference interpreter in OCaml.
- *Versions:* a feature reaches phase 4, standardization, with "full English prose *and* formalization", a
  reference interpreter, tests, and two web engines that pass them. A machine-checked proof isn't on the list.

**SpecTec** [W2, W3, W5]
- *What:* one small language for the rules, from which the document's formulas and its prose are generated.
- *Tested:* the prose was run as an interpreter: all 49,833 applicable tests passed ✓.
- *What came of it:* the community group voted in March 2025 to write future editions with it ✓. Version 3.0
  (September 2025) "is the first version of the standard that has been produced with the new SpecTec tool chain"
  ✓. Building it found "numerous bugs in the hand-crafted prose" ✓, and ten bugs in five proposals ✓.
- *Provers:* it can generate Rocq (Coq) definitions, with soundness proofs reported for 1.0 and 2.0. That is
  still a research branch, not a part of the standard's repository.

**The mechanizations** [W4, W6–W10]
- *Watt, 2018 (Isabelle):* proving type soundness found "several errors in the official specification"; some
  "meant that the type system was originally unsound" ✓. The model was written to be compared with the text line
  by line.
- *WasmCert (Isabelle and Coq), 2021 on:* 1.0, and in Coq now 2.0. The standard cites them.
- *WasmRef, 2023:* an interpreter proved to follow the Isabelle semantics, used by Wasmtime as a fuzzing oracle.
  By the paper, it had found one bug, a crash.
- *Its end:* Wasmtime removed it on 2026-11-03 ✓. The reasons given: it "hasn't been updated in quite a long
  time", fuzzing with it "hasn't turned up any issue in a very long time", and OCaml was a burden to install and
  was breaking CI. Wasmtime calls it "the spec interpreter"; the build fetched WasmRef's author's fork.
- *WasmPi (Lean 4, a 2026 preprint):* all of 3.0, 65,290 test commands, and 23 issues reported upstream.
- *Iris-Wasm, 2023:* a separation logic for programs over WasmCert, not a presentation of the semantics.

## JavaScript

**JSCert and JSRef, 2014 (Coq)** [S1]
- *What:* ES5's core, without `for-in`, parsing and most libraries. An interpreter is proved sound for the
  rules, not complete.
- *Read as:* Coq beside the standard. "[O]ne line of ES5 pseudo-code corresponds to one or two rules in JSCert."
- *Tested:* 1,796 of the 2,782 core tests ✓. *Versions:* by hand; it stayed at ES5.
- *What came of it:* bugs in drafts of ES6, in the test suite and in browsers. No role in the standard. The
  address printed in the paper now belongs to an unrelated site.

**JSExplain, 2018** [S2]
- *What:* the same semantics as an interpreter in a small functional language, with a debugger in the browser
  that steps through the program and the specification together.
- *Why it was made:* it records why the standards committee would not adopt JSCert or KJS ✓: Coq and K are "not
  easily accessible to JS programmers"; contributing costs too much; and there is no way to step through a
  program.
- *What came of it:* interest from the committee, and no adoption found.

**KJS, 2015 (K)** [S3]
- *What:* ES5.1's core and part of the library. *Tested:* all 2,782 core tests ✓. Looking for rules that no test
  used led to new tests, which found bugs in three browsers' engines.
- *What came of it:* the last commit was in 2015. No role in the standard found.

**ESMeta, 2020 on** [S4, S5]
- *What:* a tool that reads ECMA-262's own text and compiles its algorithms into an interpreter.
- *Tested:* it compiled 95.03% of the steps by itself, on average over ES7 to ES10 ✓, and after the rest were
  done by hand it passed all 18,064 applicable tests ✓.
- *Versions:* it reads the next version's text. That is why it lasts.
- *What came of it:* nine errors in ES10's text, and later 27 in ES11's with 44 in engines. Since November 2022,
  the standard's repository runs its type checker on every pull request ✓.

## K for other languages, and Ethereum

- **C in K** [K1, K1b]: C99, then C11's undefined behaviour. 99.2% of 776 GCC tests. Sold as RV-Match, which "is
  no longer actively developed or supported".
- **Java in K** [K2]: Java 1.4. Oracle refused access to its test kit, so the authors wrote 840 tests.
- **KEVM** [K3, K4]: the whole of Ethereum's virtual machine, passing its official tests. Its document, the
  Jello Paper, is generated from the K source, and its authors proposed it as the official specification. No
  adoption was found. The generated page's last change is from October 2022, and the newest version of Ethereum
  that it names is London ✓, while the source has gone on to later ones. **Generating the document isn't enough.
  Someone has to keep publishing it.**
- **EELS** [K5]: the Ethereum Foundation's own specification, in plain Python, "a spiritual successor to the
  Yellow Paper that's more programmer friendly" ✓. A full copy for each version, and a view of what changed
  between two. Its authors want it to become "the first place EIP authors go to prototype their proposals" ✓. No
  theorem, and little prose.

## CakeML, CompCert, Standard ML, Cerberus

**CakeML (HOL4)** [C1, C2]
- *What:* a large part of Standard ML, as a function with a clock. **This is the style of Verne's `reval`.** The
  authors moved from relations to it in 2016, and say it can be run on tests as well as proved about.
- *Read as:* HOL, papers, and a list of differences from SML. No rendered reference was found.
- *What came of it:* the widest reuse of any here. A verified compiler down to machine code, a program logic
  proved from the semantics (characteristic formulae, 2017), and other verified projects built on it.

**CompCert (Coq)** [C3–C5]
- *What:* C99, with a manual chapter that lists the differences from the standard. Its rules have an
  interpreter, `ccomp -interp`, proved sound and complete for them.
- *Read as:* that chapter, not the Coq. "We have not yet found any C language expert who is comfortable with
  Coq" ✓.
- *Tested:* running the semantics on test programs "found a real compiler bug in the formalised front-end" ✓ and
  gaps in the semantics. Csmith found bugs in the unproved front end, and one in the *specification* of the
  PowerPC target.
- *What came of it:* industrial use, and VST, a program logic whose proofs hold for the compiled code.

**The Definition of Standard ML** [C6]
- *What:* the whole core and module language in a book of rules, 1990, revised 1997. No prover.
- *What came of it:* it did make proofs about the language possible, and several compilers implement it. But
  "there was no institution, such as a standards committee, that could maintain and update the Definition" ✓. It
  has been frozen for over 20 years, with known errors.

**Cerberus (C)** [C7, C8]
- *What:* most of sequential C11, with the parts where the standard is unclear made into choices.
- *Read as:* a web page that runs small programs and shows, for many clauses, the standard's own paragraphs in
  tooltips.
- *Tested:* 948 of the 974 GCC tests that apply ✓.
- *What came of it:* its account of pointers became an ISO technical specification, TS 6010, in May 2025. That
  document is prose.

## Sail and the processor specifications

**RISC-V** [I1–I4]
- *What:* the instructions, their encodings and assembly syntax, privilege modes and virtual memory. Extensions
  are added one by one, and some come late. The model was chosen from five candidates after a public review in
  2019.
- *Standing:* "ISA manuals are the official prose specifications"; the Sail model is "the official formal
  specification" ✓. No rule was found for which one wins. In October 2025, the pieces of Sail shown in the
  manual were "obsolete with respect to current model" ✓.
- *Tested, and used to test:* the certification tests take their expected results from the model ✓. **That is
  the use that keeps it alive.**

**Arm** [I5–I7]
- *What:* the manual's pseudocode, made executable. Making it parse and type-check changed about 12% of its
  lines.
- *Tested:* over 11,000 test programs for the 64-bit part ✓. For the smaller v8-M specification, separately
  written properties then found twelve more bugs, two of them security bugs ✓.
- *Why it was trusted:* many uses of one source (documents, tests, checking hardware) made "a virtuous cycle" ✓,
  in which a fix from one user reached all of them.

**CHERI** [I8]: its report takes each instruction's code from the Sail model automatically, beside the prose.

**x86 in K** [I9]: 3,155 instruction variants, by outsiders. It found errors in Intel's manual, which Intel
acknowledged. The last change was in 2020.

## Python, Rust, Lua and R

**Python**
- *λπ, 2013 (PLT Redex)* [D1]: a core and a translation into it. A separate interpreter agreed with CPython on
  205 ported tests. The last commit was in 2014. The K semantics of Python 3.3 stopped in 2013 too.
- *PySem, December 2026 (Lean 4)* [D2]: **the closest to Verne of anything found.** An interpreter with fuel for
  a subset of Python 3.13, 24,232 lines ✓, that cites the manual clause by clause. Where the manual is silent, a
  recorded decision cites a run of CPython. It states its agreement with CPython as an assumption, with a name
  ✓. On 1,730 programs, 1,200 agree, and the rest are listed: 43 wrong, 465 gaps, 22 allowed differences ✓. It
  is there to prove faster interpreters right, not to define Python. No public copy was found.

**Rust**
- *The Reference* (English) is the basis for the official specification [D3]. *The Ferrocene specification*,
  adopted by the project in 2025, says that it "is not intended to be used as the normative specification" ✓
  [D4]: it exists so that compilers can be certified.
- *MiniRust* [D5]: the meaning of running code, as an interpreter in Rust-like pseudocode, "willing to sacrifice
  some precision for the significant gain in readability". Real programs are translated to it and run.
- *Where Rust is going* [D6]: an accepted 2026 project goal wants one specification that is "both legible and
  executable" ✓, and calls MiniRust "a candidate for becoming official source-of-truth" ✓. Its first requirement
  is that non-experts understand it. It is not in a proof assistant.
- *RustBelt, 2018 (Coq, Iris)* [D7]: a core of Rust and its type system. The work found "a previously unknown
  soundness bug in Rust itself" ✓. It isn't tied to a version of the compiler.
- *Miri* [D8]: an interpreter for real Rust, shipped with the compiler. It ran over 70% of the tests of 100,000
  libraries. It says that it isn't the definition.

**Lua, 2017 (PLT Redex)** [D9]: much of Lua 5.2. 9 of the 25 test files run, and those pass.

**R**
- *Core R, 2012* [D10]: rules on paper, from reading R's source.
- *CoqR, 2018* [D11]: 18,000 lines of Coq that follow R's C code line by line, so that both can be read side by
  side and updated together. 6,370 of 20,976 tests pass, "30%" ✓. It was not updated: the last work on it was in
  2022.

## Julia

**Nothing covers the whole language.** Asked in January 2021 whether Julia had an operational semantics, one of
its creators answered "In short, no" ✓ [J1]. Nothing newer was found.

| Work | Covers | Leaves out | In | Compared with Julia |
|---|---|---|---|---|
| Bezanson's thesis, 2015 [J2] | Types as sets, a subtyping algorithm | The diagonal rule | Rules and Julia code | No |
| *Julia Subtyping: A Rational Reconstruction*, OOPSLA 2018 [J3] | `<:` in 0.6.2 | `Vararg`; soundness and decidability proofs | Rules and Julia code | **Yes:** 122 differences in 7,612,469 logged queries ✓ |
| *Julia: Dynamism and Performance Reconciled by Design*, OOPSLA 2018 [J4] | The design, in prose | A formal semantics | — | It measures Julia |
| Chung and others, ECOOP 2019 [J5] | `<:` on unions and tuples | Everything else | Coq | None found |
| Belyakova, FTfJP 2019 [J6] | A small `<:` | Invariant types | Coq | None found |
| *Juliette*, OOPSLA 2020 [J7] | World age, `eval`, dispatch | Mutable state, globals | Rules, PLT Redex | 9 small programs, all agree ✓ |
| *Jules*, OOPSLA 2021 [J8] | Type stability in the IR | Dispatch and inference taken as given | Rules on paper | None found |
| Belyakova and others, PLDI 2024 [J9] | A decidable `<:` | Types that aren't "stratified"; `Tuple` distributing over unions | Rules on paper | The types people write, not Julia's answers |
| julia-in-lean, 2026 [J10] | Functions of Base, by hand | The language itself | Lean 4 | Yes, function by function |

**The 2018 subtyping paper is the nearest thing to Verne's `<:`.**
- It took Julia's answers as the thing to describe. Of its 122 differences, 120 were one bug in Julia, fixed
  once it was reported ✓.
- It found bugs, as Verne did. Seven issues are listed, and all of them are closed now.
- It leaves out `Vararg`, where Verne's #579 is. It has no proof that its algorithm fits its rules.
- Verne's covers fewer types (no `where`), takes set inclusion as the meaning, and proves its code sound and
  complete for it.

**julia-in-lean** has 8,838 properties of Base's functions, 7,072 of them proved, 745 refuted ✓. It says of
itself that it is checked "by differential testing, not by a verified compiler or a verified semantics of Julia"
✓. Verne is building that semantics. Its agreement with Julia is tested too, not proved.

**What Julia's developers have said about a specification** ✓ [J11]
- 2013, Stefan Karpinski: "Until the language settles down, having formal specifications is just one more thing
  to be out of sync."
- 2020, the same: "I would be fine with there existing a spec if someone wants to write one, I will read it and
  give feedback. If Julia devs approve it, we can make it official. [...] Otherwise we can make it official only
  for one release of the language".
- 2020, also: "I would certainly be willing to review it (but not to keep it up to date, that's on them)." In
  the same thread, they are firmly against a specification whose purpose is to have several implementations.
- The issue was closed in 2022. These are one developer's words from six years ago, not a policy.

## What this means for Verne

These are conclusions from the above, not findings of any source.

1. **Publish a document generated from the specs, not the specs.** AnTT is to Julia users what Coq was to
   JavaScript's committee. The readable forms that worked were prose with rules (WebAssembly), pseudocode (Arm,
   MiniRust) and plain code (EELS). [haskell.md](haskell.md) tries one.
2. **Name one Julia version, and say so on every page.** Staleness is what ends these. A document "for Julia
   1.14" that is right stays right. A Julia developer has said that a specification could be official for one
   release, if Julia's developers approve it and nobody keeps it newer.
3. **Give it a job that someone needs each week.** Arm's and RISC-V's lasted because tests and tools were made
   from them. Verne's first job is there: the oracle for Julia's `<:` ([julia-bugs.md](julia-bugs.md)). But an
   oracle that is hard to install and out of date is dropped, as WasmRef was.
4. **Call the agreement with Julia what it is: tested, not proved.** Do as PySem does, and publish the counts:
   agree, differ on purpose, not covered, wrong. Verne has the parts (ADR 0001's cases,
   `tests/conformance/unsupported`, the ledgers), not in one place.
5. **Say what wins** when the document and the implementation differ. Rust's Ferrocene text says that it isn't
   normative. For RISC-V, no such rule was found. For Verne: Julia wins, except where it breaks its own rule, as
   ADR 0001 allows.
6. **Don't offer it as a second implementation's rulebook.** That is the reason for a specification that one of
   Julia's creators rejected. The same person said that they would read and review one that someone else writes.
7. **To find bugs in Julia by proof, prove theorems about the language.** Soundness proofs found errors in
   WebAssembly and Rust. "A method runs only if its signature and its `where` clause hold" is Verne's candidate.

## What wasn't checked

- Guth's thesis on Python in K could not be opened, so its test results are missing.
- DBLP and Google Scholar refused or weren't asked, so the Julia list rests on arXiv, OpenAlex, GitHub and the
  authors' pages.
- Papers were searched and read in part. "None found" about a paper carries that limit.
- WasmPi's, PySem's and julia-in-lean's numbers are their authors' own.

## Sources

**WebAssembly.**
[W1] [Phases of the proposal process](https://github.com/WebAssembly/meetings/blob/main/process/phases.md).
[W2] [SpecTec has been adopted, 2025-03-27](https://webassembly.org/news/2025-03-27-spectec/).
[W3] [Wasm 3.0 completed, 2025-09-17](https://webassembly.org/news/2025-09-17-wasm-3.0/).
[W4] Watt, [Mechanising and Verifying the WebAssembly Specification](https://www.cl.cam.ac.uk/~caw77/papers/mechanising-and-verifying-the-webassembly-specification.pdf), CPP 2018.
[W5] Youn and others, [Bringing the WebAssembly Standard up to Speed with SpecTec](https://conrad-watt.github.io/papers/youn2024.pdf), PLDI 2024.
[W6] Watt and others, [Two Mechanisations of WebAssembly 1.0](https://www.cl.cam.ac.uk/~jp622/two_wasm.pdf), FM 2021.
[W7] [WasmCert-Coq](https://github.com/WasmCert/WasmCert-Coq), [WasmCert-Isabelle](https://github.com/WasmCert/WasmCert-Isabelle).
[W8] Watt and others, [WasmRef-Isabelle](https://doi.org/10.1145/3591224), PLDI 2023.
[W9] [bytecodealliance/wasmtime#15122](https://github.com/bytecodealliance/wasmtime/pull/15122), 2026-11-03.
[W10] Rao, [WasmPi](https://www.raoxiaojia.com/content/papers/wasmpi-popl2027.pdf), preprint; Rao and others, [Iris-Wasm](https://www.cl.cam.ac.uk/~jp622/iris-wasm.pdf), PLDI 2023.

**JavaScript.**
[S1] Bodin and others, [A Trusted Mechanised JavaScript Specification](https://www.doc.ic.ac.uk/~pg/publications/Bodin2014Trusted.pdf), POPL 2014.
[S2] Charguéraud, Schmitt, Wood, [JSExplain](https://www.chargueraud.org/research/2018/jsexplain/jsexplain.pdf), WWW Companion 2018.
[S3] Park, Ștefănescu, Roșu, [KJS](https://fsl.cs.illinois.edu/publications/park-stefanescu-rosu-2015-pldi.pdf), PLDI 2015.
[S4] Park and others, [JISET](https://plrg.korea.ac.kr/assets/data/publication/ase20-park-jiset.pdf), ASE 2020; [JEST](https://arxiv.org/pdf/2102.07498), ICSE 2021.
[S5] [tc39/ecma262#2926](https://github.com/tc39/ecma262/pull/2926), merged 2022-11-02; [ESMeta](https://github.com/es-meta/esmeta).

**K and Ethereum.**
[K1] Ellison, Roșu, [An Executable Formal Semantics of C](https://fsl.cs.illinois.edu/publications/ellison-rosu-2012-popl.pdf), POPL 2012; [RV-Match](https://runtimeverification.com/match).
[K1b] Hathhorn, Ellison, Roșu, [Defining the Undefinedness of
C](https://fsl.cs.illinois.edu/publications/hathhorn-ellison-rosu-2015-pldi.pdf), PLDI 2015.
[K2] Bogdănaș, Roșu, [K-Java](https://fsl.cs.illinois.edu/publications/bogdanas-rosu-2015-popl.pdf), POPL 2015.
[K3] Hildenbrandt and others, [KEVM](https://fsl.cs.illinois.edu/publications/hildenbrandt-saxena-zhu-rodrigues-daian-guth-moore-zhang-park-rosu-2018-csf.pdf), CSF 2018.
[K4] [The Jello Paper](https://jellopaper.org/evm/), last modified 2022-10-25.
[K5] [Ethereum Execution Layer Specification, 2023-08-29](https://blog.ethereum.org/2023/08/29/eel-spec); [execution-specs](https://github.com/ethereum/execution-specs).

**CakeML, CompCert, SML, Cerberus.**
[C1] Kumar and others, [CakeML](https://cakeml.org/popl14.pdf), POPL 2014; Owens and others, [Functional Big-step Semantics](https://cakeml.org/esop16.pdf), ESOP 2016.
[C2] Guéneau and others, [Verified Characteristic Formulae for CakeML](https://cakeml.org/esop17.pdf), ESOP 2017.
[C3] [The CompCert C language](https://compcert.org/man/manual005.html); [its interpreter](https://compcert.org/man/manual004.html).
[C4] Blazy, Leroy, [Mechanized semantics for the Clight subset of the C language](https://xavierleroy.org/publi/Clight.pdf), JAR 2009; Campbell, [An Executable Semantics for CompCert C](https://homepages.inf.ed.ac.uk/bcampbe2/compcert/cpp-preprint.pdf), CPP 2012.
[C5] Yang and others, [Finding and Understanding Bugs in C Compilers](https://users.cs.utah.edu/~regehr/papers/pldi11-preprint.pdf), PLDI 2011; [VST](https://vst.cs.princeton.edu/).
[C6] MacQueen, Harper, Reppy, [The History of Standard ML](https://smlfamily.github.io/history/SML-history.pdf), HOPL 2020; Rossberg, [Defects in the Revised Definition](https://people.mpi-sws.org/~rossberg/sml-defects.html).
[C7] Memarian and others, [Exploring C Semantics and Pointer Provenance](https://www.cl.cam.ac.uk/~pes20/cerberus/cerberus-popl2019.pdf), POPL 2019; [Cerberus](https://www.cl.cam.ac.uk/~pes20/cerberus/).
[C8] [WG14's projects](https://www.open-std.org/jtc1/sc22/wg14/www/projects) (TS 6010).

**Processors.**
[I1] Armstrong and others, [ISA Semantics for ARMv8-A, RISC-V, and CHERI-MIPS](https://www.cl.cam.ac.uk/~pes20/sail/sail-popl2019.pdf), POPL 2019.
[I2] [The RISC-V formal specification's public review](https://github.com/riscvarchive/ISA_Formal_Spec_Public_Review), 2019; [sail-riscv](https://github.com/riscv/sail-riscv).
[I3] [The State of the Sail RISC-V Model](https://lists.riscv.org/g/tech-golden-model/attachment/381/0/riscv-nasummit2025-sail-slides.pdf), October 2025.
[I4] [riscv-arch-test](https://github.com/riscv/riscv-arch-test).
[I5] Reid, [Trustworthy Specifications of ARM v8-A and v8-M](https://alastairreid.github.io/papers/fmcad2016-trustworthy.pdf), FMCAD 2016.
[I6] Reid, [Who Guards the Guards?](https://alastairreid.github.io/papers/oopsla2017-whoguardstheguards.pdf), OOPSLA 2017.
[I7] Reid, [ARM Releases Machine Readable Architecture Specification](https://alastairreid.github.io/ARM-v8a-xml-release/), 2017.
[I8] [CHERI ISA v9](https://www.cl.cam.ac.uk/techreports/UCAM-CL-TR-987.pdf), UCAM-CL-TR-987.
[I9] Dasgupta and others, [A Complete Formal Semantics of x86-64 User-Level Instruction Set Architecture](https://fsl.cs.illinois.edu/publications/dasgupta-park-kasampalis-adve-rosu-2019-pldi.pdf), PLDI 2019.

**Python, Rust, Lua, R.**
[D1] Politz and others, [Python: The Full Monty](https://cs.brown.edu/research/plt/dl/lambda-py/lambda-py.pdf), OOPSLA 2013; [python-semantics](https://github.com/kframework/python-semantics) in K.
[D2] Brunswic and others, [Lean-Blockchain Agentic Coding: Certifying Existing Python in Lean 4](https://arxiv.org/pdf/2612.07467), arXiv, 2026-12-04.
[D3] [rust-lang/spec](https://github.com/rust-lang/spec).
[D4] [About the FLS](https://rust-lang.github.io/fls/background.html); [Adopting the FLS](https://blog.rust-lang.org/2025/03/26/adopting-the-fls/), 2025-03-26.
[D5] [MiniRust](https://github.com/minirust/minirust).
[D6] [End-to-End Executable Rust Specification](https://goals.rust-lang.org/2026/executable-spec.html), 2026 project goal.
[D7] Jung and others, [RustBelt](https://plv.mpi-sws.org/rustbelt/popl18/paper.pdf), POPL 2018.
[D8] [Miri](https://github.com/rust-lang/miri); [its paper](https://research.ralfj.de/papers/2026-popl-miri.pdf), POPL 2026.
[D9] Soldevila and others, [Decoding Lua](https://arxiv.org/pdf/1706.02400), DLS 2017.
[D10] Morandat and others, [Evaluating the Design of the R Language](https://www.labri.fr/perso/fmoranda/pubs/ecoop12.pdf), ECOOP 2012.
[D11] Bodin, Diaz, Tanter, [A Trustworthy Mechanized Formalization of R](https://www.doc.ic.ac.uk/~mbodin/esplorado/dls18.pdf), DLS 2018; [CoqR](https://github.com/Mbodin/CoqR).

**Julia.**
[J1] [Are there Julia operational semantics available?](https://discourse.julialang.org/t/52923), 2021-01-06.
[J2] Bezanson, [Abstraction in Technical Computing](https://github.com/JeffBezanson/phdthesis), MIT, 2015.
[J3] Zappa Nardelli and others, [Julia Subtyping: A Rational Reconstruction](http://janvitek.org/pubs/oopsla18a.pdf), OOPSLA 2018.
[J4] Bezanson and others, [Julia: Dynamism and Performance Reconciled by Design](http://janvitek.org/pubs/oopsla18b.pdf), OOPSLA 2018.
[J5] Chung, Zappa Nardelli, Vitek, [Julia's Efficient Algorithm for Subtyping Unions and Covariant Tuples](https://doi.org/10.4230/LIPIcs.ECOOP.2019.24), ECOOP 2019.
[J6] Belyakova, [Decidable Tag-Based Semantic Subtyping for Nominal Types, Tuples, and Unions](https://arxiv.org/pdf/1912.08255), FTfJP 2019.
[J7] Belyakova and others, [World Age in Julia](https://arxiv.org/pdf/2010.07516), OOPSLA 2020.
[J8] Pelenitsyn and others, [Type Stability in Julia](https://arxiv.org/pdf/2109.01950), OOPSLA 2021.
[J9] Belyakova and others, [Decidable Subtyping of Existential Types for Julia](http://janvitek.org/pubs/pldi24.pdf), PLDI 2024. Also Chung's thesis, [A Type System for Julia](https://arxiv.org/pdf/2310.16866), 2023.
[J10] [julia-in-lean](https://github.com/MilesCranmer/julia-in-lean).
[J11] [JuliaLang/julia#4144, "DOC: language specification"](https://github.com/JuliaLang/julia/issues/4144), with the comments of [2020-09-10](https://github.com/JuliaLang/julia/issues/4144#issuecomment-690654133) and [the later one that day](https://github.com/JuliaLang/julia/issues/4144#issuecomment-690756759).
