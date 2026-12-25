# Log of `front-end`

## Forecast (written 2026-12-25 20:09 UTC, before the first run; not changed since)

What I had read: the brief, the kernel's log, `ir`'s README and types, the linearizer of `lower`, and the kernel's command line. Nothing had run.

| | Question | My guess |
|---|---|---|
| F1 | Can the two forms of code be brought together by renaming and wrapping? | yes; 6 places differ in kind (globals' declarations, methods, types, `Vararg`, names of builtins, refusals) |
| F2 | The 233 test programs (189 in `run`, 44 in `unsupported`) | our front end refuses 80; 145 agree with rc1, 5 differ, 3 stop in the kernel |
| F3 | The examples in `Base`'s documentation (about 1,008) | refuses 750; 220 agree, 15 differ, 23 stop in the kernel |
| F4 | What it refuses most often | macros, then `try`, then `where` and comprehensions |
| F5 | Causes of differences | 5 in our `lower`, 2 in the translation, none in the kernel |
| F6 | Size of the translation | 600 lines |


## Step 1, 20:16 UTC: `println(gcd(12, 18))`

Prints `6` through our own parser and `lower`, on `Base` from the image, at the first run of the first build (*ran*). Our code for it:

```
Main.println
Main.gcd
%2(Int64(0xc), Int64(0x12))
%1(%3)
return %4
```

Nothing in it has to be renamed: a name of the program is `Main.x`, which `Main` finds through its `using Base`, as in Julia's code. So the forms can be brought
together, and I went on.

Mistakes of mine in the translation, found by programs and corrected: a `NewvarNode` holds its slot's number, not a `SlotNumber` beside it (every `for` crashed);
`Core.Intrinsics` was looked up in the kernel's list of intrinsics instead of the module (10 programs differed).

## Where the brief was out of date

- It says 204 test programs. The two folders now hold 189 + 44 = 233. On all 233, Julia's lowerer and the same kernel: 231 the same, 1 differs
  (`unsupported/boundscheck`), 1 stops at the step limit (`run/many_methods`). That is the kernel's own score, before our front end is in question.
- `tests/conformance/run` was picked from what Verne's own evaluator runs, so our front end takes nearly all of it by construction. The examples in the
  documentation are the measurement; the test programs are a check of the translation.

## Decision: a second count, "mixed" (20:19 UTC)

A documentation example is many inputs, and one refused statement ends the program, so the statements after it are never tried. So a second mode: a refused statement
goes to Julia's `include_string`, by itself, and everything else stays ours. It isn't in the brief; it costs 25 lines, it gives a reason for *every* refused statement
instead of the first in each program, and it tries our code next to code it can't produce. The brief's own table doesn't use it.

## A finding on the way: keyword calls lose their names

`f(k = 4)` is lowered to `Core.tuple(4)` and `Core.kwcall(%1, f)`: the values, without the name `k`. In Verne's own evaluator that is harmless, since every keyword call
ends in a `MethodError` there. With the real `Base` it is a wrong program: Julia's is `Core.apply_type(NamedTuple, (:k,))` applied to the tuple. The translation can't repair
it: the name isn't in our code. It is known: crutcher/verne#2046.

## The counts, 20:26 to 20:55 UTC

Kernel `47f5ff069775cfff`, image `a0c86e0d56d6e845`, rc1's launcher `8e5d7ff145e4ed13`; test programs `0748b5c89923c2f6`, examples `bf729c01f2468123` (first 16 digits of
SHA-256; the program sets are all files in the order of their names).

| | Same | Refused | Kernel stops | Differ | Not finished |
|---|---:|---:|---:|---:|---:|
| 233 test programs, ours | 201 | 32 | 0 | 0 | 0 |
| 233 test programs, mixed | 231 | | 1 | 1 | 0 |
| 233 test programs, Julia's | 231 | | 1 | 1 | 0 |
| 1,008 examples, ours | 380 | 541 | 43 | 5 | 39 after 60 s |
| 1,008 examples, mixed | 836 | | 72 | 14 | 86 after 60 s |
| 1,008 examples, Julia's | 926 | | 76 | 2 | 4 after 60 s |

- The comparison objects: with the first character of one expected answer altered, in rc1's kept output, each script reported that program as different.
- The machine was busy (load 30 to 50), so the examples that ran out of time depend on the day. The 39 of ours ran again without a limit, and all 39 differ, each first at a `MethodError` of `Core.kwcall`: the
  kernel goes through every method of `Core.kwcall` to print the error, which takes minutes.
- A mistake of mine: I ran the whole count under a limit of 580 seconds, which killed two of its parts. They ran again in full. Long counts now run in the background, without
  a limit on the whole.
- In the counts of the documentation, the loop around the inputs is Julia's code (`try` is refused by ours). One use of Julia's lowerer in each program is the loop's own
  (the loop without inputs has it too). 19 of the 380 that agree used it more often, for code of `Base`'s own: the one input `falses(2)` is enough.

## What differs, one by one

Ours: `multidimensional-3` and `range-10` (dotted operators), `strings_util-22` and `-23` and the 39 (keyword names), `docs_basedocs-5` (the text of a lowering error).
Mixed, 14: `abstractarray-26`, `docs_basedocs-59`, `multidimensional-3`, `range-10` (dotted operators); `reduce-8`, `-10`, `-11`, `-14`, `-23` (keyword names);
`docs_basedocs-5` (a lowering error); `essentials-13` (`@inbounds` dropped); `shell-0` (a parse error's text, which the translation leaves out: Verne has it);
`cmd-0`, `refpointer-0` (the kernel: they differ with Julia's lowerer too).

## The attack, 20:47 to 21:00 UTC

A fresh agent got the claims and the files, not my reasons. It broke "where our front end takes a program, it nearly always does what Julia does, with only the listed causes": 542
programs, 29 differ, by six groups of causes that I hadn't (seven rows in the README). I ran the smallest program of each again on four sides,
`verne` from a build of the same day among them, and all held. What I had
concluded from the examples was too kind, and the page says so now. Its count of the tables agreed with mine; it didn't run the counts again.

It also found that warnings are lost, that a few refusals are blamed on the wrong part, and that 7 of the 380 agreeing examples (`binaryplatforms-0` to `-6`) are errors on both
sides for every input, so they test little.

## Forecast against result

| | Forecast | Result |
|---|---|---|
| F1 | the forms come together; 6 places differ in kind | they come together; 14 places, in 8 of which our code says less or something else |
| F2 | 233 programs: 80 refused, 145 agree, 5 differ, 3 stop | 32, 201, 0, 0 |
| F3 | 1,008 examples: 750 refused, 220 agree, 15 differ, 23 stop | 541, 380, 44, 43 |
| F4 | macros, then `try`, then `where` and comprehensions | array literals (256 of 541), then macros and names in a module (62 each); `try` 1, `where` 1 |
| F5 | 5 causes in `lower`, 2 in the translation, none in the kernel | 11 in `lower` or how Verne defines types (4 by the counts, one of them on purpose; 7 by the attack), 2 in the translation, none new in the kernel |
| F6 | 600 lines | 913 |

I was too gloomy about coverage and too hopeful about mistakes.
