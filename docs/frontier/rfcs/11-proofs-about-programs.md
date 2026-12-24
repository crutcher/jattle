# RFC 11: Proofs about Julia programs, and Verne's specs as a published semantics

> **Verdict: revise.** 2026-12-23, evening: a research phase without builds, on `rfc/11`. Code read at `1bde1a2`
> (`main`, after #864); up to `9af4afb`, `main` has changed no `.antt` file since. It follows the review of the
> same day, at `7f00e9a`.
> - **Verne's specs already work as a semantics of Julia, in one area.** The proved `<:` is used as an oracle to
>   check our fixes to Julia's own. Of the 23 Julia bugs met so far, writing or checking a spec found 4, all in
>   `<:`; comparing outputs found 5, probing Julia 5, and work on the fixes 9. Four, among them two of the
>   spec's, were known upstream already. **No proof found one.**
> - **No language was found whose definition is a prover's files.** What lasted is a readable document made from
>   the formal source, or a model that the language's own people use daily. So: a generated document, for one
>   release of Julia, starting with `<:`. In 2020 one of Julia's creators offered to review a specification from
>   outside, and called writing one a waste of their own time.
> - **The program logic is chosen:** a Hoare logic over `reval`, inside AnTT, with the fuel bound in the triple.
>   Its rules for `x; y` and `while` are checked on a toy interpreter, and need no fuel monotonicity. A visible
>   bound lets the claim itself say that `eval_ir` is reached.
> - **"About the program" has a test.** Its statement names `run_program` or `run_stmts`, and says what happens
>   at the binary's fuel, 1,000,000 steps a statement. `reval` is where the proof is done, not what the claim
>   says.
> - **The review's findings stand.** The demonstrator closes from source bytes, for loops. Exporting
>   `lower-refines` is a move of about 5,300 lines, which is RFC 04's Proposal 6. Contract arithmetic must run
>   in `BigInt` under Julia. The frame lemmas are proved, with `SameBelow` as their open premise.
> - **Two more bugs turned up.** In Verne, a `break` in a loop's condition or iterator leaves the wrong loop
>   (now on #962). In Julia 1.14, a `continue` in an inner loop's iterator is a syntax error (not filed).

*Scratch draft, 2026-12-23. Not a decision. Paths without a prefix are under `crates/verne/`; line numbers are
at `1bde1a2`, except in the claims table's rows 1–53, which were checked at `7f00e9a`. Tracked in #949. Horizon
goal: `docs/SPEC.md:29`, "Proofs about Julia programs (stretch)", #101, #356. The evidence is in
[`reviews/11/`](../reviews/11/README.md), and the first research behind it in
`docs/frontier/research/programs.md`.*

## Context

Verne is Julia 1.14's core, written in Rattle (a verified language that looks like Rust), with specs and proofs
in AnTT (a type theory that looks like Agda). One of its horizon goals (#101) is proofs about Julia programs: a
claim about what a Julia function computes, proved from Verne's semantics. A spike (#356, open) asks whether two
published calculi, Jules (type stability, OOPSLA 2021) and Juliette (world age, OOPSLA 2020), can serve as specs
for that goal.

Verne has three semantics. The program-logic question is which one proofs about programs reason on:

- **`eval_ir`** (`eval/specs/EvalIr.antt`), over the IR. SPEC says the meaning of a program is its IR. A whole
  program is `specs.run_program` (`lower/specs/Run.antt:149`): each top-level statement lowered and run by
  `eval_ir`, and from the first definition on by `eval_ir_in`, with method bodies.
- **`reval`** (`lower/specs/Reval.antt:546`), a functional big-step semantics with a clock over resolved trees
  (after desugaring and scope resolution); `lower-refines` relates lowered code under `eval_ir` to it, one
  statement at a time.
- **`eval`** (`eval/specs/Eval.antt`), the tree evaluator over `Expr`, covering M4 only.

Since #864, all three are written with one set of monads from `rattle/facts` (`Step`, `St`), chosen so that they
could be translated to Haskell.

Milestones involved (`docs/SPEC.md:244-256`): **M7** functions and dispatch (landing now, #740), **M8** heap and
arrays (#27), **M9** type parameters (#28), **M10** exceptions, `try`/`catch` (#29), **M11** modules and the
prelude in Julia, where `+` becomes a generic function (#30), **M12** metaprogramming (#31).

## Problem

**Proofs about programs** are closer than SPEC suggests for loops and straight-line code, and further away for
functions.

- **Closer:** `lower-refines` already proves that a lowered top-level statement under `eval_ir` does what
  `reval` does, and `reval` is the kind of semantics a program logic can be built on without new theory. The
  review measured it: a loop's invariant proof over `reval`, carried to `eval_ir`, is 86 lines.
- **Further:** it stops where Julia programs start. `reval` runs no method bodies, and the refinement theorem
  leaves out every definition form. A program's statements from its first definition on run by `eval_ir_in`,
  which no theorem relates to `eval_ir` (RFC 04).
- **Scale:** once M11 makes `+` a generic function written in Julia, a proof that unfolds dispatch at every
  arithmetic step won't scale, and a contract for `f` becomes silently false in a world where someone adds a
  more specific `+`.

**A semantics that others can read** doesn't exist for Julia, and Verne's can't be read by them.

- Nothing covers the whole language. The formal work on Julia covers subtyping, world age and type stability,
  each by itself.
- Verne's specs cover more of the language than any of these, run, and are tied to code by proof. But they are
  71 files of AnTT, about 10,900 lines without comments. No Julia user has read a page of them.
- They are also wrong in places, and nothing says where. Two gaps were found only when someone wrote a page
  about them, or a proof rule for them.

## Evidence

### The specs already work as a semantics

Details, and how to run it again: [julia-bugs.md](../reviews/11/julia-bugs.md).

**An oracle for Julia's `<:`.** `is_sub` (`types/specs/Atoms.antt:310`) is proved sound and complete for set
inclusion (`types/lemmas/Equal.antt:158`, `:163`), for types without `where`, and the Rattle code is proved
equal to it. The Julia patches work asks it and Julia the same questions, with a 40-line script
(`julia-1.14-patches/tools/against-verne.jl`). Its random pairs have the shapes of three known bugs (#540, #579
and #598), so the counts below are not error rates: they find those bugs again, and they measure the fixes.
*Measured* in this phase; a "wrong" answer is one that differs from Verne's:

| Julia | Pairs | Wrong `true` | Wrong `false` |
|---|---|---:|---:|
| 1.14.0-rc1 | 40,000, tuples of unions and `Vararg`s | 145 | 487 |
| 1.14.0-rc1 | 40,000, `Type{T}` against unions of kinds | 0 | 1,886 |
| rc1 with twelve local fixes | 80,000, both | 0 | 148 |

It also found that the first fix for #579 ran for minutes once #540's fix was in, which the bug's own oracle had
missed. The credit there goes to the questions asked more than to the proof.

**Where the Julia bugs came from.** 23 bugs carry the label `upstream-julia`, besides the tracker (#245):

| What found it | Bugs |
|---|---|
| The spec: saying what Julia should do (4) | #540, #579, #598, #915 |
| Comparing outputs on the same input (5) | #45, #47, #189, #370, #537 |
| Asking Julia what it does, to write it down (5) | #773, #775, #776, #916, #917 |
| Work on the fixes (9) | #918, #926, #930, #936, #937, #939, #944, #951, #961 |
| A proof that failed (0) | none |

- **Four were known upstream before Verne met them:** #540 (JuliaLang/julia#63478, opened by a Julia developer
  three months earlier), #579, #917 and #930. Nothing has been sent upstream yet (#245).
- **The specs cover only part of the list.** #915, #926 and #944 need `where`, and #936, #937 and #951 need
  closures. Verne has neither yet.
- **The proofs' part is real, but indirect.** The plan to prove `<:` sound, complete and transitive is why the
  design began with a survey of where Julia's isn't, and that survey met #540, #579 and #598. And the proof is
  why Verne's answer can be taken as right when the two differ.
- **A diff shows that two answers differ, not which one is wrong.** For that, someone had to say what `<:` means
  (#541, ADR 0001).
- **It works in both directions.** Writing one page of documentation found that Verne drops the label and value
  of 1.14's labelled jumps (quick fix 15, now #962). Writing one proof rule found that a `break` in a loop's
  condition or iterator leaves the wrong loop, and, beside it, a regression in Julia 1.14
  ([loop-conditions.md](../reviews/11/loop-conditions.md)). In both of Verne's cases the two semantics agree
  with each other, so `lower-refines` holds and can't see them.

### What "a published semantics" has meant elsewhere

Six groups of projects, with sources: [related-work.md](../reviews/11/related-work.md).

- **No project found has a prover's file or a K definition as its language's official definition.**
  WebAssembly's committee writes in SpecTec, which generates the document's rules and prose. JavaScript's runs
  ESMeta, which reads the prose. RISC-V has both, an official manual in prose and an official formal model in
  Sail. JavaScript's committee gave its reasons for not taking a Coq or K one: hard to read, dear to contribute
  to, and no way to step through a program.
- **Staleness is the usual end.** The semantics written from outside for JavaScript, Python, Lua and R stopped
  at the version they began with. The generated page of Ethereum's K semantics names London as its newest
  version, though its source is several versions ahead. Wasmtime removed its proved oracle in November 2026: it
  was out of date, had found nothing for a very long time, and needed OCaml, which was breaking CI.
- **What lasts has a weekly use.** Arm's and RISC-V's models produce tests, tools and documents.
- **Rust is going the same way:** an accepted 2026 goal asks for one specification "both legible and
  executable", written as an interpreter in Rust-like code.
- **The closest work to Verne's** is PySem (Lean 4, December 2026), a fuelled interpreter for part of Python. It
  states agreement with CPython as an *assumption* with a name, and publishes the counts: of 1,730 programs,
  1,200 agree.

**One of Julia's creators has said what they would take, and how little they want it.** On a request for a
language specification (JuliaLang/julia#4144), Stefan Karpinski wrote in 2020: "I would be fine with there
existing a spec if someone wants to write one, I will read it and give feedback. If Julia devs approve it, we
can make it official", and, if its authors don't keep it up to date, "only for one release of the language".
Later that day: "other people are volunteering us to do work that we think is a waste of time". They are also
against a second implementation. The request was closed in 2022, and a request for discussion on representing
proofs in Julia (JuliaLang/julia#49273) was closed as not planned in 2023. No process for a formal specification
was found at JuliaLang.

### What the specs would need to be read

[haskell.md](../reviews/11/haskell.md) renders two small pieces by hand, against the maintainer's yardstick on
#864: that the specs should translate directly to Haskell, "**not** a task now". (The Haskell isn't compiled.)

- **`teq`, the equality of types, goes over line for line.** Most of the specs are first-order functions over
  plain data, so most would.
- **The monad does too, and showed an error in the documentation.** Four files call it Haskell's `StateT S
  (Except E)`. It is `ExceptT E (State S)`: the state survives a stop. The other would lose a program's output
  and assignments when it throws, which Julia keeps.
- **Direct isn't yet idiomatic:** 48 lines of `reval`'s spec pass the state by hand through `then_r` and its
  like, and 6 use a library combinator.
- **A literal translation has four hazards:** subtraction that stops at 0 (132 lines), division by 0, the state
  after a stop, and types that Rattle generates.
- A document needs the same reader of AnTT's syntax as a Haskell translation, and then prose.

### What exists for proofs about programs

- `lower-refines` (`lower/proofs/Refine.antt:4938`) proves that for code `lower` produces from `r`, `eval_ir (k
  + f)` finishes with `reval`'s value, return or exception and process, for some `k` and all `f`, given `Supp`
  and three size bounds. `Refines` claims nothing when `reval`'s run is starved, breaks or continues
  (`:4922-4926`, the `other` clause is `Unit`). Its run starts from a fresh frame with every local undefined, by
  `eval_ir` without method bodies.
- `reval` is structural and big-step. Since #864 it is a step of facts' monad (`flow-core`,
  `lower/specs/Reval.antt:111`) that ends in a value or one of five stops: a throw, `break`, `continue`,
  `return`, or out of fuel (`:49-54`). `while` is `while_r` (`:420`). That is the functional big-step style with
  a clock (Owens et al., ESOP 2016), so a program logic over it needs no new theory.
- The front end and `lower` compute in the kernel. Lexing and parsing the demonstrator's 81 bytes, then
  building, desugaring, resolving, lowering and running it, each go by `refl`, given one `unfolding` line of
  helpers the specs mark opaque (`Demo.antt:45`, `:152`). *Measured* at `7f00e9a`. So claims can start from
  source bytes.
- `eval-mono`, fuel monotonicity, is proved for the tree evaluator only (`lower/proofs/EvalFuel.antt:182`). #346
  is open for `eval_ir`. Nothing states it for `reval`.
- `lower/lemmas/` holds only `RunAt.antt`, and `lower-refines` lives in `lower/proofs/`, so no other crate can
  use it. `lemmas/` are checked with the specs and can't import `proofs/`, so making it usable means moving it
  with what it uses: `Refine.antt` (4,978 lines), `RevalLen.antt` (363) and `init-other` from
  `proofs/Reval.antt`.
- `lowers_as_evaluated` is a tested property on 2,000 generated programs, not a theorem
  (`lower/src/lower_tests.rt:678-684`). Its generator draws unlabelled jumps only.
- `docs/SPEC.md:156` still says lowering "is part of the definition and has no semantic theorem".

**Where it stops.**

- `Supp` is `⊥` for the four definition forms and for `new`, "`reval` has no methods" (`Refine.antt:4571-4576`).
- `eval/lemmas/Walk.antt` (running and composing IR segments) covers body-less runs only: `walk` steps by
  `step`, not `step_with`.
- With bodies, `run_from_with r bs ci (suc f)` passes the remaining fuel to the callee
  (`eval/specs/EvalIr.antt:475-479`; `runner`'s comment at `:493-495`). So a step's result depends on the fuel,
  and `walk`, which has no fuel argument, can't be generalized without fuel monotonicity for callees.
- `runner` allows `depth = 100000` nested calls (`EvalIr.antt:490-491`). Every contract about a function needs
  "at least d levels free".
- `lw.fuel = 2^60` (`lower/specs/Lower.antt:728-729`). So any claim through `lower-refines` is about `reval` at
  that fuel, which limits its depth and each loop's turns. In the demonstrator `while_r` gets `2^60 - 5`
  iterations, so its bound `n < 2^59` is safe; `2^61` is refused.
- **The binary runs each statement for 1,000,000 steps** (`cli/specs/Lib.antt:74-75`), and `Refines` says only
  "for some `k`, and every fuel past it". So `demo-closed` isn't yet a claim about the binary. *Measured:* the
  demonstrator's loop prints its sum at `n = 50,000`, and at `n = 90,000` `verne` runs out of fuel, though the
  claim covers every `n < 2^59`.
- Mutable structs have cells in `Process.heap` since #740 (`eval/specs/Process.antt:82-90`), but `reval` can't
  run a program that defines one.
- Verne is wrong, without an error, on 1.14's labelled jumps (`Reval.antt:391`, `:468-469`;
  `Lower.antt:444-448`) and on a `break` in a loop's condition or iterator (`Reval.antt:420-425`, `:450-452`;
  `Lower.antt:432-440`, `:564-566`).

**Outside Verne.**

- Miles Cranmer's *julia-in-lean* (announced 2026-10-25) hand-writes Lean models of Base functions and has AI
  agents prove or refute promises from docstrings, the manual or obvious invariants: 8,838 properties (7,072
  proven, 745 refuted, 1,021 open) and 107 issues filed, by its README on 2026-12-23. The README says "The model
  is hand-written, so it can be wrong", and that it is checked "by differential testing, not by a verified
  compiler or a verified semantics of Julia". Verne is building that semantics, though its own agreement with
  Julia is tested too, not proved.
- The contract packages found (DesignByContract.jl, Spec.jl's `@pre`, ArgCheck.jl) are runtime checks. JET.jl
  finds errors; it doesn't verify. *Not rechecked.*

## Proposal

### A program logic over `reval` (the near horizon)

The reasons, the checked toy and the stages are in [program-logic.md](../reviews/11/program-logic.md).

1. **One triple, with a mode and a visible fuel bound:**

   ```antt
   T m K P r V H = (f : ℕ) → Room m K f → (s : S) → P s → Ok m V H (run f r s)
   ```

   Total: every fuel from `K` on ends as `V` (a value) or `H` (a stop) says. Partial: every fuel does, or runs
   out. `K` is visible because `lower-refines` runs `reval` at the fixed fuel 2^60, so a claim needs `K ≤ 2^60`
   to reach `eval_ir`. The first draft hid the bound ("some `k`"). Then the claim doesn't say whether 2^60 is
   enough, and each use has to open its proof to find out. *Measured:* on a toy of `reval`'s shape, the rules
   for `x; y` and `while` hold in both modes without fuel monotonicity ([Logic.antt](../reviews/11/Logic.antt),
   151 lines, eight planted errors refused).
2. **One proved rule per form that `reval` runs.** `while` takes an invariant and, in the total mode, a count
   that goes down. The rules are lemmas about `reval`, so there is nothing more to trust. Build two first, redo
   the demonstrator with them, and go on only if its proof gets shorter.
3. Make `lower-refines` importable by moving it, with `RevalLen` and `init-other`, into a `lemmas/` directory:
   best the new crate's in #795's split. Then a total triple over `reval`, whose `H` also refuses `break` and
   `continue`, gives a fact about `eval_ir`, by one `subst` (`Demo.antt:276-280`). The work per program is
   `Supp`, a nested tuple that mirrors the tree: give it a decision procedure (`Supp` is decidable on a concrete
   tree) proved sound, so that a program discharges it by `refl`. The size premises already follow by
   computation.
4. Contracts are stated against `(name, signature)` with a **resolution premise**: `Resolves p w "f" (Int64)
   body` (in world `w`, the table dispatches this call to this body). They need two frame lemmas, that later
   definitions leave earlier dispatch alone. *Proved in the review* over `dispatch/specs`: for tables
   (`world-frame`, [WorldFrame.antt](../reviews/11/WorldFrame.antt), 72 lines), and for the type store and the
   declarations (`store-frame`, `define-frame`, `nominal-append`,
   [StoreFrame.antt](../reviews/11/StoreFrame.antt), 104 lines), provided that `is_sub` and `more_specific`
   answer as before on old handles (`SameBelow`). *Forecast*, that premise, in `types/lemmas/`: 850–1,450 lines
   (follow-up items 3–6). **It isn't optional:** `apply` adds the call's tuple type to the store when it isn't
   there (`EvalIr.antt:216-222`, `types/specs/Lib.antt:70-71`), so the first call with new argument types
   changes the process.
5. **Why resolution premises:** once M11 makes `+` a generic function in the prelude, a proof that unfolds
   dispatch for every arithmetic step won't scale. A contract for `f` is also silently false in a world where
   someone added a more specific `+`. So keep a proved "primitive on concrete types" lemma per builtin, and
   require the prelude to preserve it. Until M11 the same side condition is about Main: `read_global` falls back
   to Base's builtin when Main doesn't bind the name (`EvalIr.antt:97-103`), so a statement-level claim needs
   "Main binds none of the names it calls, or imports them".
6. **Surface syntax:** a `VerneContracts.jl` with `@requires`, `@ensures`, `@invariant` and `@decreases`. They
   expand to no-ops or asserts under real Julia, and Verne reads them from the AST before lowering (no macro
   execution needed; `ast`'s `Expr` is generic over heads, so a macro call is already one). Contract arithmetic
   is over mathematical integers, with explicit conversion from `Int64`, since Julia's integers wrap. **The
   assertion expansion must then compute in `BigInt`** (each integer operand through `big`): with Julia's own
   `Int64` arithmetic, `2r == n(n+1)` holds for the sum loop at `n = 2^32` although it is false over the
   integers. With that expansion, running the contracts under reference Julia gives differential testing, at the
   cost of `BigInt` arithmetic in checked runs.
7. **From "some fuel" to the binary's: fuel monotonicity for `eval_ir`** (#346). With it, a claim that holds for
   every fuel past some `k` holds at every fuel, or the run is out of fuel. That is the form that is true of the
   binary. It is proved for the tree evaluator, in 191 lines (`EvalFuel.antt`).
8. **The heap, after RFC 04's Proposal 5.** First a relation, "every old cell outside this set is unchanged". A
   separating conjunction only when linked structures need it.
9. **Type stability later.** A *semantic* version of Jules's Def. 4.4 is statable over Verne today (every run on
   concrete argument types returns one type). Jules's soundness requirement becomes soundness of a small IR type
   checker, the same one RFC 10's stage 4 needs.

### A published semantics (the far horizon)

**The aim: one page that a Julia developer can read and check, then another.** Not a reference manual for
everything at once, and not the AnTT files.

1. **Name it by its scope and its release:** "Verne Core, for Julia 1.14". Then a new release doesn't make a
   page wrong, and one release at a time is all that was offered in #4144's thread.
2. **Start with `<:` on types without `where`.** It has the best evidence: proved sound and complete, compared
   with Julia, and with three open Julia bugs to show. Its nearest relatives are Chung and others (ECOOP 2019),
   who proved an algorithm for unions and tuples correct and complete in Coq, and the OOPSLA 2018 paper, which
   describes Julia 0.6.2 and leaves out `Vararg`. Verne adds `Vararg`, `Type{T}` and code that is proved to be
   the spec. The page: what a type's values are; `a <: b` as set inclusion; how it is decided (atoms, covering);
   what is proved; the three places where Julia 1.14 differs, with programs to run.
3. **Then one area at a time,** each when it has the same three things: a claim that is proved, a comparison
   with Julia, and a list of differences. Dispatch is next, since `dispatch.runs` and `dispatch.none` are
   proved. Control flow is not ready: Verne is wrong in the two places above. Julia 1.14 has bugs of its own
   there, with closures (#936, #937, #951), which Verne doesn't have yet. So an example with a labelled `break`
   should capture no variable, or say which behaviour it follows.
4. **The normative part is `specs.run_program`,** that is `lower` and `eval_ir` (with `eval_ir_in` from the
   first definition), types and dispatch, as RFC 04 proposes. `reval` is a presentation of resolved trees,
   justified by `lower-refines` for linearizing only; desugaring and scope resolution are definitions, not
   theorems, so the document should not call `reval` source level.
5. **Julia wins, unless it breaks its own rule.** Where the document and Julia 1.14 differ, the document is
   wrong, except for a bug that ADR 0001 lets Verne fix: shown, filed, and with an obvious fix. #944 shows why
   the exception is needed. 1.14 runs `g(x::S) where {T, S<:T}` with an `S` that isn't under `T`, so a document
   that copied it couldn't say that a method's parameters satisfy its `where` clause. Each page lists such cases
   with their issues, and marks a case that isn't settled as open.
6. **Generate it; never copy by hand.** For each construct: the clause in a Haskell-like notation, a sentence of
   prose, the conformance programs that exercise it, and the claim's status from the proof ledger. Build the
   reader of AnTT's syntax once, for this and for #864's Haskell. The first page can be written by hand, as an
   experiment. The second can't.
7. **Publish the counts, as PySem does.** Agreement with Julia is tested, not proved, so give it a name and a
   number: programs that agree, differences on purpose (ADR 0001), forms that are refused
   (`tests/conformance/unsupported`, 9 today), and known faults. Keep apart the **modelling limits** (depth
   100,000, `2^32` guards, 1,000,000 steps a statement, interned handles in values), gathered in one
   `WithinLimits` predicate, so theorems about programs carry one side condition, not many.
8. **Add a fidelity gate:** every form the parser accepts is modelled, refused as `unsupported`, or listed as a
   fault. Lists alone missed both faults above. *Forecast:* a generator over the parser's node kinds, each
   placed in each position that takes an expression, run under both; a loop's condition is such a position. This
   belongs with RFC 08.
9. **Keep it in use.** The oracle for `<:` is the first use. The next ones on offer: comparing the patched 1.14
   with each 1.14 release, and the same for 1.15. An oracle that is hard to install is dropped, so publish the
   driver as a binary beside the page.
10. **Engage in small pieces:**
    - bug reports with reproducers, which `upstream-julia` already collects (#245 decides when);
    - the page on `<:`, offered for review on JuliaLang/julia#4144's terms, once it has had one friendly reader;
    - contact with the julia-in-lean author about using Verne as a differential oracle for hand models;
    - a paper once a theorem about a program exists.

    Don't present it as a rulebook for other implementations: that is the purpose that was rejected in the same
    thread.

**To find Julia bugs by proof, prove things about the language.** Soundness proofs found errors in WebAssembly's
definition and in Rust. Verne has a small one: the method that `dispatch` runs is applicable (`dispatch-runs`).
Carried to `where` (M9, RFC 05), "a method runs only if its parameters satisfy its `where` clause" is the rule
that Julia breaks in #926 and #944.

## Alternatives

**For the logic** (in full in [program-logic.md](../reviews/11/program-logic.md)):

- **IR-level Hoare logic over `walk`.** It matches "the meaning is the IR", but invariants then name SSA slots
  and merge points, and proofs break whenever lowering changes.
- **Reachability logic** (K; Stefănescu et al., OOPSLA 2016). One language-independent proof system, sound for
  any operational semantics, so it would reason over `eval_ir` directly with no `reval`. It needs a small-step
  semantics and coinductive circularities, and Verne's specs are fuelled big-step functions.
- **Characteristic formulae** (CFML, Charguéraud, ICFP 2011; CakeML CF, Guéneau et al., ESOP 2017). A generator
  proved sound once, over the same rules. It can come after them, to automate them.
- **Iris-style separation logic.** Its strengths are threads and invariants about invariants, which this
  semantics doesn't have. AnTT has no impredicative sort (`rattle/antt/docs/kernel/core.md:47`), which makes it
  dear rather than impossible. Step indexing alone is no obstacle.
- **VST.** Tied to CompCert's C.
- **Gillian** (and JaVerT for JavaScript). Automation for dynamic languages, at the price of trusting an outside
  tool, a solver and a second description of Julia. Its answers aren't proofs that AnTT can use.
- **Per-program extraction to pure AnTT functions** (Aeneas-like). Pleasant for pure code; it ends at mutation.
- **Contracts plus SMT** (Creusot, Verus, Dafny). Verne has no SMT bridge; AnTT has `omega` and `grind`. Take
  their surface design, not their backend.

**For the publication:**

- **Publish the AnTT files with a guide.** The cheapest, and what JSCert did. No reader outside the provers'
  world was found for it.
- **Publish a Haskell or Rust-like interpreter as the reading form** (MiniRust, EELS). It runs, so readers can
  test it. It is the best second step: [haskell.md](../reviews/11/haskell.md) says what it needs.
- **Extract the semantics from Julia's manual** (ESMeta's way). The manual isn't written as algorithms, so there
  is little to extract.
- **A clean declarative semantics beside the specs, proved equivalent.** The best reading experience, but it
  doubles maintenance. For `<:` it exists already: `subtype` (`types/specs/Sets.antt:151`) is one line, and
  `is_sub` is proved equal to it. RFC 05 says that with `where` it is a theorem on fragments.
- **Don't publish.** The oracle and the bug reports go on without a document. This is the choice if nobody will
  keep the page current.

## Experiment

1. **The demonstrator** (review, at `7f00e9a`).

   ```julia
   let i = 0, s = 0
       while i < n
           i += 1
           s += i
       end
       s
   end
   ```

   Claim: for `n = w < 2^59`, `eval_ir` of the lowered code finishes with `w(w+1)/2 mod 2^64` for all fuel past
   some `k`. **Result (measured): supports.** `demo-closed` (`Demo.antt:283`) proves the claim. The file is 192
   non-blank, non-comment lines, 86 of them the proof proper. It adds about 1 s of wall time and peaks near 1 GB
   (most of it the crate's). `lower` and the whole front end normalise in the kernel. The planted bug (`s += i`
   before `i += 1`) is refused, as are five more. The scope is one statement, run by `eval_ir` without method
   bodies, in a process where Main holds only `n`. A `for` loop or a two-statement program needs RFC 04's
   program-level theorem first; a function needs `reval` to run bodies.
2. **One rendered area** (review): `while`, `break` and `continue`, by hand
   ([while-break-continue.md](../reviews/11/while-break-continue.md)). 39 of its 127 lines are verbatim AnTT,
   and it needs a page on reading AnTT first. Its comparison with Julia found the labelled-jump gap. *Not done:*
   no Julia user has read it.
3. **The oracle, repeated** (this phase). **Result (measured): supports.** The recorded numbers came out the
   same (Evidence, above).
4. **The logic's rules on a toy** (this phase). **Result (measured): supports,** for `x; y` and `while`. *Not
   shown:* that they shorten a proof over the real `reval`. That is follow-up item 9.
5. **The page on `<:`** (next). One page, by hand, for one Julia developer. *Supports* the publication if they
   can say, from the page alone, why `Tuple{U3,U3,U3} <: R` (#540) is wrong, and where they would file it.
   *Refutes it* if they need the AnTT, or say that the manual already told them. Follow-up item 10.

Also run in the review: the frame lemmas, checked as modules of dispatch's proofs (`check_worldframe.sh`).
`world-frame` (72 lines, 1.8–2.8 s); `store-frame`, `define-frame` and `nominal-append` (104 lines, 0.9 s with
the first cached). Five planted bugs were refused.

## Decide by

**The page on `<:`: as soon as *(b)* below is chosen.** It waits for no build and no other RFC, and its subject
won't change until M9 brings `where`.

**The logic: two rules now, the rest after RFC 04.** The first two rules and the demonstrator need only
`lower/proofs/`. Claims about programs need RFC 04's items 2 and 4 and #346, claims about functions its item 8,
and use outside the crate its Proposal 6. The frame lemmas can go into `dispatch/lemmas/` now.

**The two faults: now,** whatever the verdict. Verne runs labelled jumps (#962) and a `break` in a loop's head
wrong without a word. Model them, or refuse them as `unsupported`.

*Forecast*, the cost of deciding late: the gap between `eval_ir` and `reval` widens with each milestone, and
hand-written models of Base grow without a language semantics under them.

## Open questions

**Answered by this phase.**

- **Is a claim about `reval`, with `lower-refines`, "about the program"? No, and there is a simple test: look at
  the statement, not the proof.** A claim is about a program when it says how `run_program` on the program's
  source ends, or `run_stmts` from any process that meets a stated condition. ADR 0008 (proposed by RFC 04)
  names `run_program` the reference, and the CLI's claims rest on it. **It must also say at which fuel.** The
  binary gives each statement 1,000,000 steps, so a claim about the binary says "this answer, or out of fuel",
  or proves that the steps suffice. "At some fuel" says that the program ends, not that `verne` gets there. A
  theorem about `eval_ir` of one lowered statement, like `demo-closed`, is "about one statement". A triple over
  `reval` is a step in a proof and shouldn't be quoted alone. And no claim is about *Julia* running the program:
  that agreement is tested. *For the two researchers to confirm.*
- **Are partial-correctness claims wanted?** Yes, beside total ones, which are the default. The README's collatz
  (`README.md:55`) can have no other kind. But today a partial triple over `reval` can't be carried to `eval_ir`
  in a useful form, so it should say that it is about `reval`. (A total triple with #346 gives "this answer, or
  out of fuel" at the binary's fuel, which is another matter.)
- **Should `Supp` get a decision procedure now?** Not yet. One program needs it. Do it with the second one.

**Sharpened, for the two researchers.**

- **Who is the user?** So far, only Verne's own work: the oracle and the specs have served nobody else, and no
  bug has been reported yet. *Recommended, as a judgement:* write the first page for a Julia compiler developer.
  One of them opened #540's bug upstream, so the question that the page answers is one that they ask.
  Researchers come second: PySem and julia-in-lean show an interest. Julia programmers come last, and
  `VerneContracts.jl` waits until someone outside asks to prove something.
- **Is publication a goal or a by-product?** Three choices:
  - *(a)* a by-product: the oracle and the bug reports, and no document;
  - *(b)* **one page, on `<:`, for 1.14, then decide** (recommended). It is small, and its content is finished.
    The reader has still to be found;
  - *(c)* a goal: the whole core, generated, kept current. The related work says that this needs an owner for
    years.
- **Under what name and licence?** The name above says what it is. The repository is MIT. A document might want
  CC BY, which is the maintainer's to say.

## Related proposals

- **RFC 01, honest outcomes:** running out of fuel and "not supported" become aborts, not catchable exceptions.
  Partial claims, and fuel monotonicity for callees, survive `catch` only with it.
- **RFC 02, the machine:** the logic needs three things of it. The depth limit stated as room left
  (`move-above`), so that a contract holds above any stack. `Refines`' shape kept: some `k`, then every `f`.
  Handlers as data, for `catch`. One fuel budget (#664) is `eval_ir`'s affair.
- **RFC 04, one reference semantics:** names `specs.run_program` the reference, and supplies the bridge from
  `eval_ir` to `eval_ir_in` (its item 2), the program-level theorem (item 4), `reval` with bodies (Proposal 5,
  its item 8) and the export (Proposal 6), which is this RFC's. By its count, `lower-refines` reaches 46% of the
  top-level statements in `tests/conformance/run` today, and 19% more with the bridge. **One request, for its
  Q5:** keep `reval`'s fuel a limit on depth, whichever way a call gets its fuel. If it were used up in order,
  the logic's rules would need fuel monotonicity.
- **Quick fix 13** (export `lower-refines`): "Keep the proof where it is" can't work, since `lemmas/` can't
  import `proofs/`. Correct it to a move, with #795's split.
- **RFC 05, Stage B types:** the spec of `<:` is an algorithm; a declarative presentation is only a theorem on
  fragments. The published page covers Stage A, where it is a theorem outright.
- **RFC 08, the fidelity charter:** a published page is tagged with a Julia release, so it needs 08's version
  data: which claims, differences and conformance programs hold for 1.14, and for which build. The fidelity gate
  is its kind of check.
- **RFC 10, a performance runway:** its stage 4 needs the same small IR type checker that semantic type
  stability needs.
- **Quick fix 15 (#962):** `reval` and `lower` drop a jump's label and value. The `break` in a loop's head
  ([loop-conditions.md](../reviews/11/loop-conditions.md)) is in the same clauses, so fix the two together.
- **#864:** the name of its monad in four files should be `ExceptT E (State S)`
  ([haskell.md](../reviews/11/haskell.md)).

## Would become

- The page on `<:`, as `docs/semantics/subtyping.md` or on a site, when *(b)* is chosen.
- An issue under #101 for the program logic, with its first two rules as the first task.
- A PR putting the frame lemmas in `dispatch/lemmas/`, and an issue for `SameBelow` in `types`.
- The loop-head fault, posted on #962, whose fix changes the same clauses.
- #356 narrowed to the semantic type-stability statement.
- A later issue for the generated reference, once RFC 08's version data exists.

## Follow-up work

This RFC is complete when the demonstrator checks on current `main` and is redone with the logic's first two
rules, both frame lemmas are proved in `dispatch/lemmas/` with `SameBelow` proved rather than assumed, and, if
*(b)* is chosen, a Julia developer has read the page on `<:`. The rest of the logic waits for RFC 04.

Forecasts are for `main` at `1bde1a2`, by reading. Nothing below was built in this phase.

1. [ ] **Recheck the demonstrator on current `main`.** Port `docs/frontier/reviews/11/Demo.antt` and
   `check_demo.sh`. It stays a module of `lower/proofs/` checked by the script, with no crate change.
   - *By reading:* `Refines`, `lower-refines` and the start states have the same text. `Supp` gained two node
     forms and `r_new` an argument, so the hand-written tuple still fits. Every name that it opens still exists.
     The `refl` steps now go through `st-core` and `Affine.set`, which are `abbrev`s and compute; #911's trouble
     is with `grind`, not `refl`. The risk is in two `grind` lemmas, `while-stop` and `while-iter`, because
     `while_r` is now written with `bind_view`. The probes that print may need `printed_raw` opened
     (`eval/specs/Builtins.antt:892`).
   - Forecast: under 30 lines changed, probably under 10; one build of `//crates/verne/lower:lower.dev`, then
     script runs. If quick fix 15 or the loop-head fix lands first, the probes `qf15-a` to `qf15-c` take new
     answers, and `while_r` changes under the two lemmas.
   - **Done when:** `check_demo.sh` passes at the starting commit, `demo-closed` proves the claim as stated, the
     RFC's planted bug is refused again, and the RFC states the new line count, time and memory.
2. [ ] **Land both frame lemmas in `dispatch/lemmas/`.** Move `WorldFrame.antt` (72 lines) and `StoreFrame.antt`
   (104 lines) from `docs/frontier/reviews/11/`, list them in `dispatch/specs/Lemmas.antt`, and import `Later`
   and `world-frame` from the new module. `SameBelow` stays a premise in this step.
   - *By reading:* `crates/verne/dispatch` is unchanged since `7f00e9a`, and every import still exists. The
     files' header changes: a `lemmas/` file here has no `ThisTarget` module line and takes `◌<◌` from
     `Prim.Native.Nat`, as `lemmas/Dispatch.antt` does.
   - Forecast: the 176 proved lines, with a few header lines each; one or two builds.
   - **Done when:** `bazel build //crates/verne/dispatch` proves them, the review's five planted bugs are
     refused again, and `dispatch/PROOFS.md` and `dispatch/README.md` list the new claims.
3. [ ] **`SameBelow` under more declarations.** Prove that appending declarations to a well-formed, declared
   store with `DeclsOk` leaves `is_sub` (`types/specs/Atoms.antt:310`) alone on old handles. No blocker found:
   `atoms` doesn't read the declarations, and `cover` reads them only through `nominal_le`, which
   `nominal-append` covers. It needs an "atoms name only old declarations" lemma, mirroring `BelowBy`
   (`types/lemmas/Fuel.antt:29`), and a `covers_node` congruence.
   - Starts from: item 2. *By reading:* the lines cited are unchanged since the review.
   - Forecast: 200–250 lines.
   - **Done when:** `bazel build //crates/verne/types` proves it, with a planted bug refused (for example,
     agreement claimed for a declaration index at the old length).
4. [ ] **`teq-ext`, then `SameBelow` under a bigger store.** Prove that `teq` (`types/specs/Atoms.antt:304`)
   gives the same answers on old handles when the store grows by a `Prefix` (`types/lemmas/Stable.antt:88`), by
   strong induction on handles with `trans-below` (`types/lemmas/Equal.antt:134`). Then prove `is_sub` unchanged
   on old handles through `is_sub-sound`, `is_sub-complete` (`types/lemmas/Equal.antt:158-166`) and `mem-ext`
   (`types/lemmas/Stable.antt:252`). The direct route fails because the store's length sets the step budgets
   (`length store`, `deep store`) and the `Vararg` split bound (`bound store`), so the old types' atoms change.
   - Starts from: nothing on the branch. *By reading:* `types/lemmas/Merge.antt:60` and `:420` now have
     `intern-prefix` and `prefix-trans`, which help.
   - Forecast: 300–500 lines. The review found this part stuck on `teq-ext`.
   - **Done when:** `bazel build //crates/verne/types` proves `teq-ext` and the bigger-store half, with a
     planted bug refused for each.
5. [ ] **`SameBelow` for `more_specific`.** `term`, `od` and `ms` (`types/specs/Specific.antt:36`, `:358`,
   `:320`) run on `fuel store = 4 * deep store` and call `is_sub`. Prove fuel stability and that lookups stay
   below the old prefix, then combine with items 3 and 4.
   - Starts from: nothing on the branch. *By reading:* unchanged since the review.
   - Forecast: 300–600 lines.
   - **Done when:** `bazel build //crates/verne/types` proves it, with a planted bug refused.
6. [ ] **`define-frame` with no open premise.** From items 3–5, prove `SameBelow s d s' d' (length s)` whenever
   `s` is a `Prefix` of `s'` and `d` a prefix of `d'`, both stores well-formed and declared, with `DeclsOk`.
   Restate `define-frame` in `dispatch/lemmas/StoreFrame.antt` with those premises in place of `SameBelow`.
   **[inferred]** That `define_defs` and `declare_defs` (`eval/specs/Define.antt:52-72`) meet these premises is
   the next lemma, in `eval`, and isn't scoped here.
   - Starts from: items 2–5.
   - Forecast: **[inferred]** 50–100 lines. Items 3–6 together: 850–1,450 lines.
   - **Done when:** `bazel build //crates/verne/dispatch` proves the restated `define-frame`, `types/PROOFS.md`
     and `dispatch/PROOFS.md` list the new claims as proved, a planted bug (a store that isn't a prefix) is
     refused, and the RFC states the measured lines against the forecast.
7. [ ] **(Optional) A decision procedure for `Supp`.** `Supp` is decidable on a concrete tree. Write one with a
   soundness proof in a new file under `lower/proofs/`, so that the demonstrator's hand-written `Supp` goes by
   `refl`. Wait for a second program that needs it.
   - *By reading:* two more node forms than at the review. One catch: for a `for` loop, `Supp` speaks about
     every label number (`Refine.antt:4567`), so deciding it needs a lemma that `Supp` doesn't look at a
     context's labels.
   - Forecast: **[inferred]** 100–250 lines.
   - **Done when:** `bazel build //crates/verne/lower` proves its soundness, `Demo.antt` uses it by `refl`, and
     a planted bug (the procedure accepting a `⊥` form) is refused.
8. [ ] **One Julia user reads the rendered area,** `docs/frontier/reviews/11/while-break-continue.md`. Not an
   agent's work. Superseded by item 10 if *(b)* is chosen: `<:` is the better first page, since control flow is
   wrong in two places.
   - **Done when:** the RFC records whether the reader followed it, and where they stopped.
9. [ ] **The logic's first two rules over the real `reval`.** Port `t-seq` and `t-while` from
   [Logic.antt](../reviews/11/Logic.antt), add the step to `eval_ir` (a total triple with `K ≤ lw.fuel`, `Supp`
   and the size premises gives a fact about `eval_ir`), and redo the demonstrator with them, in a module of
   `lower/proofs/`.
   - Starts from: item 1.
   - Forecast: 250–400 lines; three to six builds of `lower.dev`.
   - **Done when:** the demonstrator is proved by the rules, a planted wrong invariant and a planted bound over
     2^60 are refused, and the RFC gives two numbers: the demonstrator's own proof against item 1's 86 lines,
     and the rules' lines, which only a second program can pay back. If the demonstrator's proof isn't shorter,
     say so and stop there.
10. [ ] **The page on `<:`** (if *(b)* is chosen). Written by hand, from `types/specs/Sets.antt`,
    `types/specs/Atoms.antt`, `docs/design/types.md` and ADR 0001's cases 0004–0006, in the notation of
    [haskell.md](../reviews/11/haskell.md). Every example is run on the reference Julia and on Verne.
    - Forecast: 150–250 lines, no builds.
    - **Done when:** a Julia developer has read it, and the RFC records what they could and couldn't answer from
      it.
11. [ ] **Fuel monotonicity for `eval_ir`** (#346), for code without bodies first. Then state `demo-closed` at
    every fuel: this answer, or out of fuel.
    - Starts from: nothing for the lemma, item 1 for the restated claim.
    - Forecast: **[inferred]** 80–200 lines; the tree evaluator's took 191, over more forms. RFC 02 changes the
      machine, so prove it over 02's `s_run` if that has landed.
    - **Done when:** `eval` proves it, the demonstrator's claim holds at fuel 1,000,000 as "this answer, or out
      of fuel", and a planted bug is refused (the claim without "or out of fuel").

**Depends on:** nothing outside this RFC, for items 1–7 and 9–11. Within it, item 3 starts from item 2, item 6
from items 2–5, and item 9 from item 1. Item 8 needs a reader, and item 10 the choice of *(b)* and a reader.
Quick fix 15 and the loop-head fix change `while_r`, so land them before item 9 if they are close. Quick fix 13,
RFC 04's Proposal 6 and #795's split are needed only to move the demonstrator into a crate, which this work
leaves out. The rest of the logic, a `for` loop's claim over a program, and any claim about a function wait for
RFC 04. **[inferred]** Parametric types, next on `main`, may change `types/specs/Atoms.antt` or `Specific.antt`
while items 3–6 are in progress, and the page's title says "without `where`" for that reason.

**Touches:** `dispatch`: new `dispatch/lemmas/WorldFrame.antt` and `dispatch/lemmas/StoreFrame.antt`,
`dispatch/specs/Lemmas.antt`, `dispatch/PROOFS.md`, `dispatch/README.md`. `types`: a new file in `types/lemmas/`
(**[inferred]** name, such as `Grow.antt`), `types/specs/Lemmas.antt`, `types/PROOFS.md`, `types/README.md`; no
change to `types/specs/*.antt` or `types/src/`. `lower` (items 7 and 9 only): new files in `lower/proofs/` and
`lower/proofs/Lib.antt`; no change to `Refine.antt`. Docs: `docs/frontier/reviews/11/`, this RFC, and item 10's
page.

## Review: claims checked

Rows 1–53: checked by the review on 2026-12-23 against `7f00e9a` and `julia +1.14.0-rc1` unless the row says
otherwise, with line numbers at `7f00e9a`. The research phase looked up each code citation that the text still
uses at `1bde1a2`. They hold, at the lines that the text now gives. Row 40 is superseded by row 68, and row 61
adds to row 38. Rows 54 on: checked by the research phase, 2026-12-23, evening, at `1bde1a2`. Paths as in the
RFC; the files named without a folder are in `docs/frontier/reviews/11/`.

| # | Claim | Verdict | Evidence |
|---|---|---|---|
| 1 | Three semantics, `eval_ir`, `reval`, `eval`, at the paths given; `eval` covers M4 only. | confirmed | `eval/specs/EvalIr.antt`, `lower/specs/Reval.antt`, `eval/specs/Eval.antt:1` ("The definitional interpreter of M4 (#286)"). |
| 2 | SPEC says the meaning of a program is its IR. | confirmed | `docs/SPEC.md:155-156`. |
| 3 | `reval` is over "resolved source trees". | partly | Over `Res`, after `desugar` and `sc.resolve` (`Demo.antt:64-65`); RFC 04's review: not source level. Reworded. |
| 4 | Milestones at `docs/SPEC.md:244-256`; M11 makes `+` a generic function. | partly | The table is at 244-256. M11's row says "the prelude in Julia"; that `+` becomes generic is this RFC's inference, not SPEC's words. |
| 5 | `lower-refines` proves lowered top-level code under `eval_ir` does what `reval` does. | partly | `Refine.antt:5038`: one statement, from a fresh frame, by `eval_ir` without bodies; `run_program` switches to `eval_ir_in` at the first definition (RFC 04's review). Reworded. |
| 6 | `reval` runs no method bodies. | confirmed | `Reval.antt:115-116`: `value_call_r` runs builtins only, else `threw unsupported`. |
| 7 | The refinement theorem leaves out every definition form. | confirmed | `Refine.antt:4712-4716`. |
| 8 | Calls make each step's result depend on fuel. | confirmed | `EvalIr.antt:477-479` (`step_with (r f)`), `:496-501`. |
| 9 | Nothing in the tracker records a program logic, contract language or publication plan. | confirmed | `gh issue list --search` on titles: "program logic", "hoare", "publish spec" none; "contract" only Rattle contracts (#117, #122, #287, #354, #563). |
| 10 | `lower-refines` at `Refine.antt:5038`, with `Supp` and three size bounds. | confirmed | `Refine.antt:5038-5041`. |
| 11 | `Refines` claims nothing for a starved run (`Refine.antt:5022-5026`). | confirmed | The `other` clause (`:5026`) is `Unit`; it also covers `broke` and `continued`. |
| 12 | `reval` is structural big-step with `Flow`; `while_r` at `Reval.antt:289`. | confirmed | `Reval.antt:38-44`, `:289-298`. |
| 13 | Functional big-step with a clock is Owens et al., ESOP 2016. | confirmed | Owens, Myreen, Kumar, Tan, "Functional Big-Step Semantics", ESOP 2016. |
| 14 | A program logic over `reval` needs no new theory. | confirmed | `Demo.antt:217` (`loop`): plain induction over `while_r`, rules as lemmas. |
| 15 | `eval-mono` is proved for the tree evaluator only, `EvalFuel.antt:182`; #346 open. | confirmed | `lower/proofs/EvalFuel.antt:182`; #346 open. |
| 16 | `lower/lemmas/` holds only `RunAt.antt`, so no other crate can use `lower-refines`. | confirmed | `git ls-tree 7f00e9a crates/verne/lower/lemmas/`. |
| 17 | `lowers_as_evaluated` is tested on 2,000 programs, `lower_tests.rt:678-685`. | confirmed | `:684` `Config { cases: 2000, seed: 1 }`, after `check_kept` at `:683`, in `lowering_agrees_with_the_tree_evaluator` (`:678`). |
| 18 | `docs/SPEC.md:156` says lowering has no semantic theorem. | confirmed | `docs/SPEC.md:155-157`. |
| 19 | `Supp` is `⊥` for all five definition forms (`Refine.antt:4712-4716`). | partly | Five `⊥` clauses, but `r_new` (`new`) isn't a definition: four forms and `new`. Comment at `:4711`. |
| 20 | `Walk.antt` covers body-less runs only. | confirmed | `eval/lemmas/Walk.antt:1-8`: `walk` uses `step`, not `step_with`. |
| 21 | `run_from_with` passes the remaining fuel to the callee (`EvalIr.antt:477`; comment `:496-497`). | confirmed | `EvalIr.antt:477-479`, `:496-497`. |
| 22 | `depth = 100000` (`EvalIr.antt:494`). | confirmed | `EvalIr.antt:493-494`. |
| 23 | `lw.fuel = 2^60` (`Lower.antt:678`). | confirmed | `Lower.antt:677-678`, `1152921504606846976 = 2^60`. |
| 24 | Claims through `lower-refines` are bounded by 2^60 steps of `reval`. | confirmed | Demonstrator: `while_r` gets `lw.fuel - 5` iterations; `n < 2^59` closes, `2^61` refused. |
| 25 | `field_of` answers only tuples (`Builtins.antt:761-766`). | confirmed, since superseded | True at `7f00e9a`. On `main`, #815 (`23a6c5d`) adds `p.x` through `getproperty`; `field_of` unchanged. |
| 26 | julia-in-lean: 8,838 properties (7,072/745/1,021), 107 issues, 1.13.2 and 1.15-dev; README says models can be wrong. | partly | Figures match the README as of a 2026-11-07 commit; they changed over time (910, 9,798, 6,452, 8,838) and the 2026-10-25 announcement gave about 400 bugs, 75 filed. Quotes confirmed. Dated in the RFC. |
| 27 | No K, Coq, Isabelle or Lean semantics of Julia; subtyping 2018 and 2024, Juliette, Jules, a thesis (arXiv 2310.16866). | confirmed | None found. 2018: Zappa Nardelli et al., OOPSLA; 2024: Belyakova et al., PLDI; arXiv 2310.16866 is Chung's thesis; Juliette also has a PLT Redex model (added). |
| 28 | DesignByContract.jl, Spec.jl, ArgCheck.jl are runtime checks; JET.jl doesn't verify. | not rechecked | Programs report only. |
| 29 | Wasm adopted SpecTec in 2025 because prose, formal rules and Coq in parallel doubled the work. | partly | The SpecTec post (2025-03-27): prose and formal rules by hand doubled the work; Coq was a further burden. Reworded. |
| 30 | Rules are lemmas about `reval`, so their soundness is free. | confirmed | `Demo.antt:185-192` (`while-stop`, `while-iter`), by computation. |
| 31 | Export `lower-refines` by a re-export with a transfer lemma from `lower/lemmas/`. | wrong | `lemmas/` are checked with the specs and can't import `proofs/` (verne skill; RFC 04's review). The proof must move: `Refine.antt` 5,078 lines, `RevalLen.antt` 390, `init-other`. The transfer itself is one `subst` (`Demo.antt:276-280`). |
| 32 | The world-frame lemma is provable now over `dispatch/specs`. | confirmed, for tables | `WorldFrame.antt:96`, 72 lines, checked by `check_worldframe.sh`; plants refused (`w ≤ min`, prepended entries). Store and declarations growth (`Define.antt:41`, `:50`, `:63`): `StoreFrame.antt` proves `dispatch` depends on them only through `is_sub` and `more_specific` (`store-frame`, `define-frame`) and that `nominal_le` survives appended declarations; the `types` premise `SameBelow` is forecast. |
| 33 | Contract arithmetic over the integers, and running contracts under Julia gives differential testing for free. | partly | Julia 1.14, sum loop at `n = 2^32`: `r = -9223372034707292160`; `Int64` `2r == n*(n+1)` is `true`; `2big(r) == big(n)*(big(n)+1)` is `false`. Free only with a `BigInt` expansion. |
| 34 | Verne reads contracts from the AST before lowering, with no macro execution. | confirmed | `ast/specs/Lib.antt:35-45`: `Expr` is generic over heads, so a `macrocall` node is an `Expr`; desugaring would strip it. |
| 35 | A semantic version of Jules's Def. 4.4 is statable today. | not checked | Plausible; not attempted. |
| 36 | `reval` is the source-level presentation, justified by `lower-refines`. | wrong | `lower-refines` covers linearizing only; desugaring and resolution are unproved definitions (RFC 04's review). Reworded; reference named `specs.run_program`. |
| 37 | The modelling limits are depth, `2^32` guards, fuel and interned handles. | partly | Those exist; missing: 1.14 forms parsed but run wrong. `Demo.antt:306-328`: `break _ 42` and `break blk 42` give `nothing` in `reval` and `eval_ir`; Julia gives `42` and `syntax: break blk is not inside a @label blk block`. |
| 38 | JuliaLang has no formal-spec process. | confirmed | None found; JuliaLang/julia#49273 (an RFD on representing proofs) closed as not planned, 2023-11-26. |
| 39 | `upstream-julia` collects bug reports. | confirmed | `AGENTS.md:80`, `README.md:99`; the label exists. |
| 40 | Iris needs impredicativity, which AnTT may not support (unverified). | confirmed | `rattle/antt/docs/kernel/core.md:47`: "No impredicative sort". |
| 41 | AnTT has `omega` and `grind`. | confirmed | `rattle/antt/docs/primer-pitfalls.md:62`; `grind` throughout `Demo.antt`. |
| 42 | RFC 05 says a declarative `<:` is a theorem on fragments only. | not rechecked | RFC 05 not read for this review. |
| 43 | Demonstrator: `n = w < 2^59` gives `w(w+1)/2 mod 2^64` for all fuel past some `k`. | confirmed | `Demo.antt:283-286`, `demo-closed`. |
| 44 | Forecast 150–400 lines. | confirmed | 192 lines in all, 86 for the proof proper. |
| 45 | Whether `lower` normalises in the kernel. | confirmed | `Demo.antt:45` (`parsed`), `:106` (`r-is`), `:152` (`from-bytes`), all `refl`. |
| 46 | Planting `s += i` before `i += 1` fails the proof. | confirmed | `from-bytes` computes 45; 13 claims refused. |
| 47 | Rendered area for `while`, `break`, `continue`, read by a Julia user. | partly | Written (`while-break-continue.md`, 39 of 127 lines AnTT); not yet read by a Julia user. |
| 48 | Exporting `lower-refines` is a quick fix that can go before RFC 04. | wrong | See 31; it is RFC 04's Proposal 6, with #795's split. |
| 49 | The program logic needs `reval` to run method bodies, which RFC 04 proposes. | confirmed | Row 6; RFC 04's review re-sequences it after RFC 02's machine and #664. |
| 50 | The README's collatz terminates only conjecturally. | confirmed | `README.md:53-65`. |
| 51 | (Item 4's premise) Later definitions only add entries born after the current world. | confirmed | `Define.antt:63-70`: `define_defs` appends an entry with `min = world + 1` and `max = none`, and moves the world on; nothing deletes an entry yet. |
| 52 | (Review) `dispatch` reads the store and declarations only through `is_sub` and `more_specific`. | confirmed | `dispatch/specs/Lib.antt` (`applicable`, `beats`); `StoreFrame.antt`'s `store-frame` checks it, and dropping `more_specific` from the premise is refused. |
| 53 | (Review) `break _ 42`, `break blk 42` and `continue blk` as whole programs. | confirmed | `Demo.antt`'s `qf15-a` to `qf15-c`: `run_program` prints `nothing`, `nothing`, `3`; Julia 1.14.0-rc1 prints `42`, then `` syntax: `break blk` is not inside a `@label blk` block ``, then `` syntax: `continue blk` is not inside a `@label blk` loop ``. Clauses unchanged on `main` at `70af947`. |
| 54 | The oracle's counts: 145 and 487; 0 and 1,886; on the patched build 0 and 2, 0 and 146. | confirmed | Eight runs of `against-verne.jl` on two builds of Julia, seeds 1 and 2, 20,000 pairs each, and four more on the build with twelve fixes, with the same counts. The `verne` driver was built at `f7dff84`; `types/` is the same at `1bde1a2` but for `specs/Typeof.antt`. |
| 55 | The oracle found #579's slowdown, which the bug's own oracle missed. | confirmed, from the notes | The bug's README and the patches' `PROCESS.md`. Not reproduced: the first version of the fix is gone. |
| 56 | What found each of the 23 bugs, and that four were known upstream. | confirmed | `julia-bugs.md`, from each issue's text, #541, and the commits. #45 was fixed in 1.14 and #926 has no reproducer script; the other 21 were reproduced on rc1. JuliaLang/julia#63478 read: open since 2026-09-28. |
| 57 | No proof found a Julia bug. | confirmed | No issue or commit says so. #245's first line lists proofs among the sources, without a case. |
| 58 | No language found has a prover's files or a K definition as its official definition. | none found | `related-work.md`. A search can't prove it. |
| 59 | Wasmtime removed WasmRef in November 2026. | confirmed | bytecodealliance/wasmtime#15122, read in full. |
| 60 | PySem: 1,200 of 1,730 programs agree; agreement with CPython is a named assumption. | confirmed | arXiv 2612.07467, read at those passages. The authors' own numbers. |
| 61 | A Julia creator wrote that an outside spec could be made official, if Julia's developers approve it, and for one release only if nobody keeps it current. | confirmed | JuliaLang/julia#4144, comment 690654133, 2020-09-10, read whole with the later one of that day. |
| 62 | The OOPSLA 2018 paper covers `<:` in 0.6.2 without `Vararg`, and differs from Julia on 122 queries. | confirmed | The paper: 122 of 7,612,469, of which 6,014,476 are non-trivial. |
| 63 | Four files name facts' monad `StateT S (Except E)`, which is another monad. | confirmed | `rattle/facts/lemmas/State.antt:2` and `README.md:33`, `:47`; `eval/specs/Monad.antt:2`, `:15`; `eval/README.md:72`. `St S E A = S → Step E A × S` (`State.antt`) keeps the state on a stop. |
| 64 | Julia keeps assignments and output after a throw. | confirmed | A probe on rc1, in `haskell.md`. |
| 65 | The specs are 71 files and 10,863 lines without comments and blank lines. | confirmed | Counted over `crates/verne/*/specs/*.antt`. |
| 66 | The rules for `x; y` and `while` need no fuel monotonicity. | confirmed on a toy | `Logic.antt`, `t-seq` and `t-while`, checked with no cache; eight planted errors refused. Not checked on `reval`. |
| 67 | The first draft's `Returns` (a hidden bound) can't be carried through `lower-refines`. | partly | From the claim alone, no: `lower-refines` is stated at `lw.fuel` (`Refine.antt:4938-4942`), and the bound may be larger. By opening the proof, yes: on the toy, AnTT accepts reading the bound back out of a hidden-bound claim and using it at fuel 2^60. |
| 68 | Iris needs what AnTT lacks. | partly | Impredicative quantification, yes (`core.md:47`). Step indexing alone needs nothing special. So dear, not impossible. |
| 69 | In Verne, `break` in a loop's condition or iterator leaves the enclosing loop. | confirmed | Two programs run on rc1, 1.13.5 and a `verne` built at `f7dff84` (`loop-conditions.md`). |
| 70 | In Julia 1.14, `continue` in an inner loop's condition or iterator is a syntax error. | confirmed | rc1 and the 2026-12-23 nightly refuse; 1.10.11, 1.12.6 and 1.13.5 run it. Cause at `src/julia-syntax.scm:5191-5200`. No upstream report found. |
| 71 | The demonstrator still fits `main`. | expected, not run | By reading: `Refines`, `lower-refines` and the start states have the same text; `while_r` doesn't. |
| 72 | The frame lemmas still fit `main`. | expected, not run | `crates/verne/dispatch` is unchanged since `7f00e9a`, and every import exists. |
| 73 | "The process is unchanged" can be false for a call of a user's method. | confirmed, by reading | `apply` interns the call's tuple type (`eval/specs/EvalIr.antt:216-222`), which grows the store when the type is new (`types/specs/Lib.antt:70-71`). |
| 74 | The binary's fuel is 1,000,000 steps a statement, and the demonstrator's loop exceeds it. | confirmed | `cli/specs/Lib.antt:74-75`. A `verne` built at `f7dff84` prints the sum at `n = 50,000` and runs out of fuel at `n = 90,000`. |
