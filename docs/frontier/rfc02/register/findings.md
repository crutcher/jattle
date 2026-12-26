# Findings

Bugs, gaps and traps that we confirmed. Each goes to an issue as soon as it's confirmed; *suspected* ones wait here.

## In Julia

| Id | Status | Finding | Issue | Note |
|---|---|---|---|---|
| F1 | filed | `0.0 * min(0.0 - x, 1.0)` gives `-0.0` at `x = 0.0`. **New in 1.14** | crutcher/verne#2206 | LLVM adds `nsz` |
| F2 | filed | A function that splats its argument, called with a `const` array, keeps the values from compile time: `largest(v) = max(v...)` returns a stale maximum | crutcher/verne#2207 | `Tuple(XS)` in every version from 1.10; one's own functions since 1.13 |
| F3 | filed | `Core.compilerbarrier` with an unknown setting crashes compiled code | crutcher/verne#2208 | since 1.11 |
| F4 | filed | `isdefinedglobal(m, name, false)` says `true` for an imported name when compiled | crutcher/verne#2209 | since 1.12 |
| F5 | filed | A method that calls `invoke` on a builtin hangs the compiler | crutcher/verne#2210 | since 1.12 |
| F6 | filed | `nextpow(2, x)` is negative above 2^62 | crutcher/verne#2211 | known upstream since 2022 |
| F7 | filed | Whether a `muladd` rounds once depends on loops, on a plain product beside it, and on `-O1` or `-O2` | a comment on crutcher/verne#1541 | allowed by Julia's manual |
| F8 | suspected | rc1 crashes when a closure made from changed code is called with its type known | – | seen once by `rfc02/lanes`; may be a misuse of internals |

| F9 | filed | `Core._svec_len(1)` crashes compiled code, as `compilerbarrier` does | the same cause as crutcher/verne#2208 | internal; found by calling 138 primitives both ways |

## In Verne

| Id | Status | Finding | Issue | Note |
|---|---|---|---|---|
| F20 | filed | Reading a value copies all of it, so an immutable list is quadratic | crutcher/verne#1725 | |
| F21 | filed | The recursion allocates a dispatch cache on each call only to throw it away | crutcher/verne#1726 | |
| F22 | filed | The call and type depth are `cli`'s, whatever profile the host runs | crutcher/verne#1727 | |
| F23 | filed | `copy`, `drop`, `===`, `print` and `typeof` recurse on a value's nesting | crutcher/verne#1728 | |
| F24 | filed | Out of memory ends in a core dump, and the output so far is lost | crutcher/verne#1737 | |
| F25 | filed | In `sub_env`'s spec a `where` variable can't stand for a value, so its completeness theorem's "no" can differ from Julia's | crutcher/verne#1823 | |
| F26 | filed | A call's cost grows with the program, and with the types that it only asks about | a comment on crutcher/verne#1175 | |
| F27 | filed | The ledger says that lowering's output is proved well formed; it wasn't | a comment on crutcher/verne#1616 | `main` is proving it now (crutcher/verne#2035) |
| F28 | filed | A limit on calls bounds the native stack and not the memory of waiting calls: 1.3 GB at 50,000 calls of a function with 100 locals | crutcher/verne#2214 | |
| F29 | filed | The parser's limit can hide behind another error; and a limit on calls prints what a program's own `StackOverflowError()` would | a comment on crutcher/verne#1255 | |
| F30 | filed | After the depth diagnostic, parsing goes on a hundred times slower inside a body or a condition | a comment on crutcher/verne#108 | |
| F31 | filed | A write that is answered from the trace breaks the theorems that no run depends on its trace | a comment on crutcher/verne#2191 | nothing built yet; said again on 2026-12-25 |
| F32 | filed | Julia: `<:` forgets a tuple's length once its count is fixed elsewhere; compiled `isa` answers wrongly | crutcher/verne#2234 | 1.10 to the nightly |
| F33 | filed | Julia: `<:` says yes with a variable below one that a `Union` bounds; compiled `isa` answers wrongly | crutcher/verne#2235 | 1.10 to the nightly |
| F34 | filed | Julia: a method refuses a value of its own declared type, `f(::Pair2)`, because normalizing makes a variable diagonal | crutcher/verne#2236 | also refutes the theorem planned in crutcher/verne#1371 for whole types: a comment there |
| F35 | filed | `lower`: a chain of comparisons calls `Base`'s operator and not the program's, `<(a, b) = false; 1 < 2 < 3` is `true`; the specification makes the same choice | crutcher/verne#2265 | silent, in `verne` too |
| F36 | filed | `lower`: reading a name made only of underscores is accepted, `f(_) = _` | crutcher/verne#2266 | silent, in `verne` too |
| F37 | filed | `lower`: a dotted operator is a call of a global that nothing defines, `1 .+ 2` ends in an `UndefVarError` for `.+` | a comment on crutcher/verne#2093 | in `verne` too; it should be refused until broadcasting is lowered |
| F38 | fixed | The definition made up a layout for types that have none: `getfield(Vector{T}, :layout)` with a free `T`, `Real` and `Tuple{Real}` give a null pointer in rc1, on which `Base` throws `UndefRefError`; and it gave each type its own, where rc1 shares one between `P{Int}` and `P{UInt}`. The number came from the type's name, and with a free variable from that variable's: **a second place, after `objectid`, where a program saw how many objects were made** | 10 of 20 small programs differed. Repaired by rc1's rule (`layout_uses_free_typevars` and who shares a record), read in its C code: `many_layouts` 20 of 20, and `many_records`, 91 more with the rule's odd cases, which also read the record through the pointer, 91 of 91; ran, 2026-12-25. Proved: all types of a declaration that have a free variable give one and the same pointer (`Fields.antt`, `same_layout`) | `Record.antt`, `record_for`; `Layout.antt`, `waits_in`. What still differs is in `DECISIONS.md`, under *Layout records*. Found by a second opinion |
| F39 | fixed | The definition's engine contract asked an engine to show the very value that a run ends with (`Meaning.antt`, `Engine.seen`), and a value holds an object's name: no engine without names could meet it | proved by a second opinion, checked by us from nothing, 2026-12-25. Repaired: what the host sees of an ending is `End`, which has no value in it: it came back, an exception of this type fell through, it left with n, it stopped for this reason. `honest`, `finishes`, `beginning_of` and `agree` hold in these terms (`Driven.antt`), proved, from nothing | an uncaught exception's text is the program's own to write, before it ends (`DECISIONS.md`, 11). Whether two *states* are the same to everybody is still Q15. The contract on `main`'s evaluator (crutcher/verne#2247) relates the two ends and wasn't affected |
| F40 | open | Our two machines treat `x = f(…)` differently: the small one under the proofs of `Base` (`prove-base/antt/src/Kernel.antt`, `into`) stores the slot **and** the statement's own value, the definition (`Step.antt`, `put_value`) and rc1 (`interpreter.c`) only the slot | read in all three, 2026-12-26. Of 297 such assignments in the 323 exported bodies none is read that way | a bridge from those proofs to the definition has to say so: one test for each body would do. Found by the research on `research/stackless-horizons-20261225` |
| F41 | open | The column `touches` of `definition/table.tsv` says less than the rows do: `add_int` and `slt_int` are listed as touching nothing, and read the definitions; `jl_genericmemory_copyto` lacks the same letter; and a row that throws with a text makes an object first | read, 2026-12-26 | so "135 rows touch nothing" is too high. The letters should come from the function `touches`, and not by hand |
| F42 | open | The definition's engine contract (`Meaning.antt`, `Engine`) refuses three engines that we want: one that forgets an object nobody can reach, one whose fast functions make fewer objects than `Base`'s code, and one that stops early because its own memory is full | proved in AnTT by a second opinion, checked by us from nothing, 2026-12-26 | the first two were known (Q15); the third is new. The contract on `main`'s evaluator (crutcher/verne#2247) wasn't examined for it |
| F43 | open | The definition: for a field whose type is no type, the `TypeError` says "in typeassert" where rc1 says "in Q, in type definition" | `run/struct_field_type_error`, the one wrong answer of C20 | being repaired on `rfc02/yardstick` |
| F44 | open | The definition: in code that comes as data, a statement that is only `nothing` is read as nothing to do, though its value may be read later (`z = begin end`); the run stops | `run/blocks` | being repaired on `rfc02/yardstick` |
| F45 | open | The definition: the `world` of an `UndefVarError` is an `Int`, in rc1 a `UInt`; `Base`'s hint for that error then finds no method, and every program that shows one stops | 14 of the 1,241 programs | being repaired on `rfc02/yardstick` |
| F46 | open | The definition refuses a valid struct with a field like `A{T,1}`, its own type applied to a number, with a `TypeError` | found while repairing F43; none of the 1,241 programs has one | |
| F47 | fixed | The exporter wrote an `IdDict` whose keys are numbers as rc1 laid it out, though the definition's `objectid` of a number isn't rc1's: `d[1]` would have found nothing, silently. It asked whether `hash` agrees, and an `IdDict` looks by identity | shown with one key, 2026-12-26: rc1 puts it in cell 21 of 32, the definition looks in cell 5. No table that `Base` starts with has such a key, so no count is affected. Found while designing one image of all of `Base` | repaired in `definition/tools/export.jl`; now only symbols and strings count as the same |
| F48 | open | The kernel, three mistakes around `try`, all silent: a `catch` goes on in the newest world and not in the one where its `try` began (a handler doesn't keep the world); an exception that is caught and thrown again elsewhere gets an equal backtrace; `catch_backtrace()` isn't empty when nothing is being handled | 40 small programs about `try` with rc1's answers, 2026-12-26: 36 the same, these three differ, one stops at `malloc`. The definition's handlers do keep the world | the programs become tests when they join the trunk |
