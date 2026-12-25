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
