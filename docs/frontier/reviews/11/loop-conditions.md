# `break` and `continue` in a loop's head: one bug in Verne, one in Julia 1.14

For [RFC 11](../../rfcs/11-proofs-about-programs.md). 2026-12-23. Found while working out the rule for `while`
in [program-logic.md](program-logic.md). **Neither is filed.** The first is a candidate for a quick fix, beside
quick fix 15 (#962), whose fix changes the same clauses. The second is for the Julia patches work to judge.

A `while` loop's condition can hold a `break` or a `continue`: `while (x = next(); x == 0 && break; x < 9)`. So
can what a `for` loop goes over. Which loop do they belong to? Julia's lowering answers. A `while` becomes
(`src/julia-syntax.scm`, `expand-while`, at 1.14.0-rc1)

```scheme
`(symbolicblock loop-exit
                (_while ,(expand-forms (cadr e))
                        (symbolicblock loop-cont ...
```

and `expand-for` puts its iterators in the same place: inside `loop-exit`, outside `loop-cont`. So **`break`
leaves this loop, and `continue` belongs to the loop around it.**

## 1. Verne: a `break` there leaves the wrong loop

```julia
for i in 1:2                          for i in 1:3
    while (break; true)                   for j in (i == 2 && break; 1:1)
    end                                   end
    println(i)                            println(i)
end                                   end
println(99)
```

| | The first prints | The second prints |
|---|---|---|
| Julia 1.14.0-rc1, 1.13.5 | `1`, `2`, `99` | `1`, `2`, `3` |
| Verne | `99` | `1` |

*Measured*, with a `verne` built at `f7dff84`; the clauses are the same at `1bde1a2`. With no loop around it,
`while (break; true) end` ends normally in Julia, and Verne says that it isn't supported.

**Cause.** Both semantics run the condition, and the iterator, in the context outside the loop.
- `reval`: `while_r` runs `go c k s` and `for_r` runs `go c it s`, and a `break` passes through `then_r` to the
  enclosing loop (`crates/verne/lower/specs/Reval.antt:420-425`, `:450-452`).
- `lower`: `while_node` and `for_node` lower them before they add this loop's labels to `Ctx.loops`
  (`crates/verne/lower/specs/Lower.antt:432-440`, `:564-566`).

They agree with each other, so `lower-refines` holds and can't see it. This is the same kind of gap as the
labelled jumps ([while-break-continue.md](while-break-continue.md)): the program is accepted, runs, and gives a
wrong answer without a word. No conformance program has a jump in a condition. No issue was found for it.

**Fix.** A `break` from the condition or the iterator ends this loop with `nothing`. In `lower`, their context
pairs the enclosing loop's `continue` label with this loop's exit. With no enclosing loop there is no `continue`
label, so the pair in `Ctx.loops` needs an optional first part, and `RCtx.in_loop` needs to say which jumps are
allowed. *Forecast:* 20–40 lines of spec, the code to match, and 80–200 lines in `Refine.antt`'s `while` and
`for` cases and the lemmas on `InLoop`. Add both programs to `tests/conformance/run`.

**Already right in Verne:** `continue` in either place.

## 2. Julia 1.14: `continue` in an inner loop's condition or iterator is a syntax error

```julia
found = Dict(1 => [10, 11], 3 => [30])
for i in 1:3
    for x in @something(get(found, i, nothing), continue)
        println(i, " ", x)
    end
end
```

| Julia | Result |
|---|---|
| 1.10.11, 1.13.5 | `1 10`, `1 11`, `3 30` |
| 1.14.0-rc1 (`31c5bbd0476`), the 2026-12-23 nightly | ``syntax: `continue` inside an anonymous `@label` block is not allowed`` |

*Measured.* **A regression:** the program has no `@label` block, and "skip this one if there is nothing to loop
over" is a natural use of `@something`. The smallest form is `for i in 1:2; while (i == 1 && continue; false)
end; println(i); end`, which prints `2` up to 1.13.5 (1.10.11 and 1.12.6 checked too).

**Cause.** An anonymous `@label` block and a loop use the same label inside, `loop-exit`. To refuse `continue`
in such a block, the compiler looks for a `loop-exit` between the `continue` and its target
(`src/julia-syntax.scm:5191-5200`; `JuliaLowering/src/linear_ir.jl:324-333` has the same check). In an inner
loop's condition or iterator, it finds the inner loop's own `loop-exit` and takes it for a block. The check came
with JuliaLang/julia#61016 (`a018142a29`).

**Beside it, a second check that disagrees with the first.** With no loop around it, `for j in (break; 1:1) end`
runs in 1.13.5, and rc1 says ``unlabeled `break` outside of a `while` or `for` loop``. That check
(`JuliaLowering/src/validation.jl:196-204`) allows a jump in a `while`'s condition and not in a `for`'s
iterator, though the lowering treats the two alike.

**A fix to try:** give the two different names, or have the check pass over a `loop-exit` that belongs to a
loop. `break` isn't affected.

**Upstream:** no report found (issues searched 2026-12-23 for the message and for `continue` with `@label`).
JuliaLang/julia#62323 fixed two other bugs with labelled breaks in JuliaLowering.
