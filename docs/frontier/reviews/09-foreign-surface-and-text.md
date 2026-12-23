# Review brief: RFC 09, The foreign surface: a ledger, Julia's `Char`, one Unicode crate, and a regex subset

This brief is the whole prompt for a fresh Opus session that reviews RFC 09 on the local branch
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
  succeeds), that branch is yours; rename it with `git branch -m review/rfc-09`. Otherwise make one:
  `git worktree add ../review-rfc-09 -b review/rfc-09 scratch/frontier`.
  Your RFC is 09.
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
- Edit only your RFC (`docs/frontier/rfcs/09-foreign-surface-and-text.md`). Put experiment files under
  `docs/frontier/reviews/09/`, or, for changes to crates, in separate commits titled `spike: ...`, so the
  RFC edit can be taken alone. If another RFC, the index or a quick fix needs a change, say so in your
  RFC's "Related proposals" section; don't edit them.
- Commit on `review/rfc-09`, with messages that end
  `Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>`. Don't merge into `scratch/frontier`.
- Don't push, open pull requests, file issues, or comment anywhere on GitHub or JuliaLang. The
  maintainer decides what becomes public.
- Never write the user's email address into any file or message.

**Done means:** the verdict block at the top, the claims table at the bottom, the experiment run or
scoped, commits on `review/rfc-09`, and a final message that gives the branch, the last commit, the
verdict, and anything the maintainer has to decide.

## This RFC

### The file and its sources

- The RFC: `docs/frontier/rfcs/09-foreign-surface-and-text.md`.
- Research it draws on: `docs/frontier/research/foreign.md` (all), `fidelity.md` (hashing, libm),
  `heap.md` (§2.3, identity and addresses).
- Probes: `docs/frontier/research/probes/foreign/` (`o.jl`–`u.jl`, `sz.jl`, small outputs `f.txt`–`h.txt`).
- Code: `crates/util/utf8`, `crates/util/normalize`, `crates/verne/lexer/src/unicode.rt`,
  `crates/verne/lexer/specs/Unicode.antt`, `tools/julia/{unicode_tables,nfc_tables}.jl`. Rattle:
  Rattle's `rattle/library/core/src/num/elementary/`, `docs/THREAT_MODEL.md`.

### Claims to check first

1. **`Char` layout:** `"a\xff\xc0\x80b"` has four characters; `reinterpret(UInt32, "a\xff"[2]) ==
   0xff000000`. Then read #744 (`gh issue view 744`, read only) and `main`'s current state: has `Value`
   gained strings or a `Char` since `7f00e9a`, and in which layout? This decides whether "now" is still now.
2. **Regex on the printing path.** `alignment` for `Real`, `Complex` and `Rational` calls `match`
   (`base/show.jl:3213-3229`). Find out *which* printing calls reach `alignment`. If only `text/plain`
   display of arrays and matrices does (`display`, `show(io, MIME"text/plain"(), v)`), and `println(v)`
   doesn't, say so: then regex is needed only once Verne prints the way the REPL does.
3. **Hashing:** `Dict(:zeta=>1,:alpha=>2,:beta=>3,:gamma=>4)` order, stable across processes;
   `hash(::Symbol) = objectid` (`base/hashing.jl:296`); `src/symbol.c:23-28`; `src/builtins.c:554, 563, 573`.
   Then test the open point: are `objectid`s of *types* (`Int`, a user `struct`) the same across processes,
   and across a struct defined in `Main` against one in a module?
4. **PCRE2's match limit:** `occursin(Regex("(a+)+\$"), "a"^40*"b")` raises "match limit exceeded".
5. **The table facts:** utf8proc 2.12.0 and Unicode 18.0.0; the lexer's linear `in_ranges`; the 10,000-entry
   limit (`tools/julia/nfc_tables.jl:75`). Find out what imposes that limit (AnTT, Rattle or the
   generator) and whether it is per array or per file.
6. **#103's count** of about 728 foreign symbols (closed issue; read it).

### Questions to press on

- **Is "Char now" still cheap?** If #744 has already landed a layout, what does changing it cost today?
- **Does Verne use Rattle's elementary functions anywhere today?** `git grep` for `elementary`, `exp`,
  `powf` and the like in `crates/`. If not, the rule is a guard, not a fix.
- **Binary search against a trie, and the cost of a computed sortedness fact.** Is there a cheaper proof
  route, for example a generator that emits the sortedness proof, or a spec stated on the search?
- **SPEC's portability rule.** Does `docs/SPEC.md:16-18` forbid an interim PCRE2 binding, or only require
  that a Rattle version can fill the same interface later? Quote it, and say which reading the RFC needs.
- **The ledger before Base loading.** Is it worth maintaining before #101 starts, or should it be generated
  once, when needed?
- **Dependence on RFC 02.** The "interface" status assumes RFC 02's effect requests. What happens to OS-level
  symbols if RFC 02 is dropped?
- **The decide-by points**, especially regex "on the Base-loading horizon" given claim 2's answer.

### The experiment

Three pieces. The regex coverage spike fits in one session (extract Base's regex literals, classify the
constructs, a backtracking prototype in Python or Julia, difftested against rc1 on patterns from that
grammar); put its files under `docs/frontier/reviews/09/`. The ledger rescan fits partly: rerun the
symbol scan on 1.14's `base/` and classify a sample. The category-table spike needs a Rattle/AnTT build:
try it if time allows (a scratch crate under the common build rules), and report the AnTT time for a
computed `sorted table = true` fact at 1,000 and 4,000 ranges. The RFC also names a cheap `Char` check:
can #744's planned representation hold `'\xff'` and `'\xc0\x80'` as distinct values?

### Watch out for

- Run Julia probes as scripts and with `-e` separately when output might depend on history.
- `show` and `display` take different paths; name the one you traced.
- PCRE2's match limit depends on build options; report the exact error text you got.
- Don't change `crates/` except in `spike:` commits, and don't regenerate the checked-in tables.
