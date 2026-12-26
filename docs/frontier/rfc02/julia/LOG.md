# julia-bugs: log

## 2026-12-25, start

**Ran** each issue's reproduction on 1.14.0-rc1, on the plain branch that becomes rc2 (`d29eb39ddf`), and on our combined build (`verne/1.14-next`, `5c86b770af`):

| Bug | rc1 | rc2's branch | ours |
|---|---|---|---|
| #2207 | wrong | right | right |
| #2236 | wrong | wrong | wrong |
| #2209 | wrong | wrong | wrong |
| #2234 | wrong | wrong | wrong |
| #2235 | wrong | wrong | right |
| #1174 | wrong | wrong | wrong |
| #2210 | hangs | hangs | hangs |
| #2208 | crashes | crashes | crashes |
| #1151 | wrong | wrong | right |
| #1150 | crashes | crashes | right |

- The brief takes #2207 as open. Upstream fixed it (commit 5380d51b68, 2026-12-17, merged for the backports on 2026-12-22): no branch of ours is needed. To do: check its effects, and find what made it wrong in 1.13.
- #2235, #1151 and #1150 are right in our combined build on these inputs only. To do: find which commit does it, and try a second input for each.

**Forecast, before any fix:** of the ten, 8 end with a proved fix: 1 upstream's (#2207), 3 by fixes that we have (#2235, #1151, #1150), 4 new (#2209, #2236, #2208, #2210). Least sure: #2234 and #1174.

## The causes, and what each fix does

Every cause was tested with a second input that it predicts. *C-only* means: a new C library under rc1's own image.

- **#2207, upstream's.** The cause is older than 1.13. A method that only splats its argument counts as consistent in 1.10 already, and one's own `two(v) = add(v...)` keeps old values on 1.10.11, 1.11.9, 1.12.6, 1.13.5 and rc1. For `max(v...)` one effect was missing until 1.13: 866c61de6e (upstream 57353, 2025-02-11) says that `afoldl` terminates. Prediction, right: on 1.12.6 one's own loop goes stale as soon as it claims to terminate. The effects that upstream's fix names (reads the argument's memory, can throw unless the elements can't be undefined) are right; the search below found no stale answer with them.
- **#2236.** `S` occurs once, so its bound `T` takes its place; then `T` occurs twice and is diagonal. Wrong whenever the bound names an outer variable in covariant position. **Verne's proved `normalize_g` does the same** (ran, `types_driver_unproved`: `gnorm 020106505122717060` gives `AbstractVector{Tuple{T1, T1} where T1<:Integer}`, as rc1 does), and the unproved kernel's copy too (read).
- **#2209.** Only an implicitly imported constant (partition kind 4) with `allow_import=false` differs, in 36 combinations. An `allow_import` that isn't a constant folds wrongly too.
- **#2234.** Known upstream as issue 39099, still open, with a `@test_broken` that the fix makes pass.
- **#1174.** A replaced method stays in the table, and counted in three places: the copied order, the lookup, and the invalidation. **My first fix was wrong:** three spellings of one signature gave a method that nobody could call (7.7% of random calls against rc1's 1.0%). The oracle found it before the commit; no reproduction would have.
- **#2210, #2208:** as the issues say.
- **#2235** is fixed by 91982e0507, **#1151** by a2d20e01cf (upstream 64829), **#1150** by d6a4f4a4a4: stepped through the branch's commits, two inputs each.

## The search over Base

3,992 functions of `Base`, `Core` and nine submodules; 41 kinds of arguments that can change, alone or with one or two others; 549,040 calls, of which inference called 52,318 foldable. Each foldable call was compiled with `const` arguments, the arguments were changed, and the answer compared with a call at run time.

- **Our build: no stale answer.** One hit, `swapfield!` on an immutable dictionary, differs only in which of two errors comes first.
- **rc1, the control:** it finds the splat, in the 4 of the 12 parts that ran there.
- Not covered: keyword arguments, more than three arguments, a program's own types and methods, state that isn't an argument.

## Found on the way

- Compiled `Core._svec_len([1,2,3])` returns raw memory; at run time it is a `TypeError`. 1.12.6 to rc1.
- **Stale code with no replacement:** `f(::Real,::Any)=1; f(::Integer,::Vararg)=2; f(1,"b"); f(::T,::T) where T>:Union{Int,String}=3; f(1,"b")` still gives 2, and is ambiguous if it wasn't called before. Right in 1.11.9; wrong in 1.12.6 and rc1. The source has a `TODO` for it.
- `f(::T,::AbstractString) where T=1; f(::Any,::String)=2; f("a","a"); f(::T,::Vararg{T,1}) where T=3` is the same bug, without a type that names two others.
- **Two unequal tuple types are `==`:** `Tuple{T,Vararg{T}} where T<:Real` and `Tuple{S,Vararg{T}} where {T<:Real,S<:T}`; `(1, 2.0)` is only in the second. `<:` wrongly says yes in 1.11.9, 1.12.6 and rc1, and with our fixes; 1.10.11 is right. Equal types share a parameter, so with #2236 fixed the one made first stands for both.
- `typeintersect` loses values on rc1 for other pairs than those of #2234, and still does.
- `invoke_in_world` sometimes runs an older or a deleted method, on rc1 more often than with our fix. Not reduced to a small program.

## What the attacker broke

A fresh Opus got the six fixes and what they claim, without my reasons. **Three of the six claims fell,** and none of the three to the oracles that I had written for them:

- **#1174: a crash that rc1 doesn't have** (1.11.9 has it). A replacement can make an ambiguous call unambiguous, in favour of a third method. A caller compiled as "always throws" was kept, and ran into the end of its code. Repaired: a replacement drops every edge to its signature. My oracle only looked at calls after the last definition, never at code compiled in between.
- Rerunning its generator found **a second crash, after deleting the replacement:** the old method is back, and the methods that won over the deleted one can be tied with it. Repaired in the deletion: their callers and cache entries go as well.
- **#2236: a gap.** An upper bound also went into another variable's lower bound. Repaired. Ours does it too.
- **#2234: `typeintersect` lost values that rc1 keeps.** rc1 got them from the wrong `<:`, through the shortcut "if `a <: b`, then `a`". Repaired: only the plain question `a <: b` is strict.
- #2210 (13 forms of `invoke`), #2208 (3,375 settings) and #2209 (7,128 checks) held.

**After the repairs, ran:** its three programs are right. Twelve seeds of random definitions and deletions, 99,120 checks: no crash, and 8 wrong answers in the current world, from two sequences that rc1 gets wrong as well, and which need neither a replacement nor a deletion. rc1 on three seeds: 718 wrong answers and 25 crashes in 28,000 checks. In an *older* world (`invoke_in_world`): 278 wrong with our fix, 262 on rc1 in its smaller run. Normalizing 2,211 random types: 2 wrong, both the two types that are `==`; rc1 has 8 in 671.

## The combined build

`verne/1.14-wave1` at `a8d7ff81de`: `verne/1.14-next` (`5c86b770af`) and the six commits. The C library that was measured starts with sha256 `63ca0b4af12563c9`.

- **My merge broke it once:** `verne/1.14-next` has a `subtype_env` of its own that can run without an outer query, and the joined code read a field of that missing query. The build crashed while making its own image. The six branches never had it.
- **Ran:** the ten issues' programs and the attacker's are right. Of the 37 reproducers in the workbench 30 are right; the other 7 print the same on `verne/1.14-next` without these commits.
- **Ran, against a known answer:** 48,879 types as parameters, none changes a value (7 differ under `==` only); 405,411 questions `<:` about counts, no wrong yes and no wrong no; 415,932 calls on tables with replaced methods, 54 differ from the same table without them. In four more runs (874,596 calls) each difference was classified: 99 of 100 are stale in the same way in a table where nothing is ever replaced, so they are the older bug with three methods; the last one has the same three methods, but needs its calls at certain moments. None is a wrong order. 7,560 checks of definitions and deletions: wrong only in older worlds (42).

## Proofs and cost

- `prove.sh` on the combined build: for all six the new tests fail without the fix and nothing else does, the suites pass with it, and no other reproducer gets worse. It says NOT PROVED for the missing `Assisted-by` line (left out on purpose), and for #1174, #2236, #2234 and #2208 because they don't apply to today's master without a conflict.
- Clang's garbage-collection check found one missing annotation in #1174, now added (on dd98d5f9bf `prove.sh` has no other complaint about #1174 than those two); the library's machine code is the same with it. Its 17 complaints about `codegen.cpp` are there without our commits too.
- **Cost of #1174,** the attacker's extreme case (1,500 methods, each defined three times), three runs, ours against rc1 built from source: adding one method that is tied with all of them 0.47 to 0.52 s against 0.22 to 0.24; redefining the 1,500 0.28 to 0.33 s against 0.42 to 0.48; 100 lookups after 400 respelled definitions 0.04 s against 0.48 to 0.55. Adding a wide method that is tied with none: no difference (1,000 methods, three times each: 4.6 ms both).
- The attacker left a process that ignored its time limit. It had stopped working at the limit and was stuck while exiting, so it says nothing about the fix.

## The whole test suite

- `full.sh` on a8d7ff81de, 57 minutes: 70,792,805 tests pass, 9 don't, in four suites. Pkg and cmdlineargs fail in the same places without our fixes, and FileWatching passes by itself. Compiler/special_loading failed only on our build.
- **That one isn't from the fixes.** `julia-warm` had put a compiler image into the tree that was made in another folder. The image keeps the full paths, `base/Base.jl` turns them into `../../../OTHER/...`, and the package Compiler is then no longer taken for the copy in Base. Of nine builds the suite passes on the four with an image of their own and fails on the five with a borrowed one. The same commits, built with an own image, pass.
- The final combined commit is dd98d5f9bf. It differs from a8d7ff81de by one annotation, which only Clang's checker reads. On it, seven suites (special_loading and the bugs' own) pass, 322,218 tests with none failing, and the six reproducers print no BUG; on rc1 they print 14. The whole suite wasn't run again on it.
- So that it can't happen again (the user asked for this): `julia-warm build --own` makes the image in the tree, `full.sh` refuses a build without one, and `build.sh` uses it. A second agent's review found two mistakes in the first version, both repaired.

## Ported to Julia's master (2026-12-25, evening)

napes decided that all six go into the batch, and asked for ports, notes on the larger impacts, and up-to-date issues.

- **The branches:** `verne/NAME-master` on `napes/julia`, one commit each on af869d68b6 (1.15.0-DEV); together `verne/master-wave1` (9b29eb552d). #1174 changed most: master has a general helper for the dispatch cache, so ours went, and both places call master's. #2236 keeps master's new `inst_type_w_` call. #2234 and #2208 only had tests in the way.
- **Ran, each alone:** built, its suites pass, its reproducer is clean. On plain master 24 of the new checks fail, all on lines that these commits add.
- **Ran, known answers:** 652,204 questions about counts, 0 wrong (plain master 2,774 of 916,725); 86,250 types as parameters, 0 change a value (4 differ under `==` only; plain master 2,154 and 9,307 values).
- **#1174's differences sort themselves now.** The check in the workbench builds, for each difference, the same table without calls (is the order wrong?) and with only one of the equal signatures (is the same old code left with no replacement?). 187,476 calls on master: 38 differ, 1,316,088 on 1.14: 108 differ, and every one is the older bug, crutcher/verne#2283. No wrong order. My first version tried only the last of the equal signatures, and left a third of the differences unexplained. With nothing ever replaced, plain master has that bug 34 times in 616,524 calls and plain 1.14 35 times in 1,279,800.
- **Real code:** 564 modules (DifferentialEquations, Makie, Distributions, Documenter and what they need), 136,113 methods, on 1.14 with and without the six. Load 10.9 to 11.5 s against 11.0 to 12.3; 6,224 instances invalidated on both sides; a new method in `convert`, `show`, `*`, `getindex`, `similar` costs the same. 1,877,695 answers of `<:` between methods of one function: none differs. 10 signatures keep a longer form as a parameter, each equal to the type as written. Two packages don't load on 1.14 at all, with or without us (Interpolations, FastAlmostBandedMatrices), and some that need them.
- **#1174's worst case on master,** three rounds: 0.42 to 0.44 s against 0.20 to 0.21 for one method that ties with 4,500; lookups 0.036 s against 0.49 to 0.52.
- **Clang:** the 20 complaints about `codegen.cpp` and `cgutils.cpp` are on plain master too. The rest is clean.
- **Two mistakes of mine.** I had missed that #2234 is crutcher/verne#1138, found the day before. And I nearly wrote that 5380d51b68 isn't on the 1.14 line: it's there as a merge under another name, which showed only because the example was right where I expected it to be wrong.
- **Filed:** crutcher/verne#2283, #2284, #2285.

- **Ran, the whole suite, all six together on master:** 70,844,557 pass. 14 fail, in `Pkg` and `REPL`, in the same places as on plain master on the same machine. 32 minutes with 12 workers.
- **Posted (2026-12-26):** a comment on each of the six issues and on crutcher/verne#1138, and the master issue crutcher/verne#245 has a table "Bigger impacts". The texts for upstream are in the workbench, each with a place for the line about AI use, which napes words.
