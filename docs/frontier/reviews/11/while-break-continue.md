# `while`, `break` and `continue` in Verne Core, as RFC 11's rendering would print them

Scratch for the review of RFC 11, at `7f00e9a`. This is the two pages the RFC's experiment asks for: one
area of the published semantics, rendered by hand the way a generator would from the AnTT, so that the
cost can be seen and someone can judge whether it reads. No Julia user has read it yet; that part of the
experiment is still open. Every AnTT block below is copied from the sources it names, unchanged.

## What Julia 1.14 does

`while cond; body; end` evaluates `cond`; if it is `true` it runs `body` and starts again, if it is `false`
the loop's value is `nothing`, and if it is anything else Julia throws
`TypeError: non-boolean (Int64) used in boolean context`. `continue` skips to the next test of `cond`;
`break` leaves the loop. Each iteration of the body is a fresh local scope. Outside a loop, `break` and
`continue` are syntax errors. Julia 1.14 adds labelled forms (NEWS, #60481): `break name [value]`,
`break _ [value]` and `continue name`, and breakable `@label` blocks.

## The source-level rules (`crates/verne/lower/specs/Reval.antt`)

A node ends in one of six ways. `reval` runs a node in a context `RCtx` (here, only whether a loop encloses
it matters) and a state `RState` (the locals and the process), and returns how it ended and the state.

```
pub data Flow : Type 0 where
  value : Value → Flow
  threw : Exception → Flow
  broke : Flow
  continued : Flow
  returned : Value → Flow
  starved : Flow
```

A condition decides only if it is a `Bool`; a part that does not end with a value ends its node too:

```
decide_r (bool t) on_true on_false s = cond t (on_true s) (on_false s)
decide_r other on_true on_false s = (threw (type_error other), s)

then_r (value v, s) k = k v s
then_r (other, s) k = (other, s)
```

The loop. `f` is fuel for its iterations, a modelling device that Julia does not have: a loop that runs out
of it ends `starved`, which every theorem treats as "no claim".

```
while_r zero go c k body s = (starved, s)
while_r (suc f) go c k body s = then_r (go c k s) (λ v. decide_r v
  (λ s1. let r = go (in_loop_r c) body s1 in elim r.0 [
      | value w ↦ while_r f go c k body r.1
      | continued ↦ while_r f go c k body r.1
      | broke ↦ (value nothing, r.1)
      | other ↦ (other, r.1)
    ])
  (λ s1. (value nothing, s1)))
```

`break` and `continue` are flows, legal only where `in_loop_r` has marked the context:

```
jump_r j c s = cond (RCtx.in_loop c) (j, s) (threw unsupported, s)
...
  cond (same_head h (HeadToken KwBreak)) (jump_r broke c s) (
  cond (same_head h (HeadToken KwContinue)) (jump_r continued c s) (
```

## What the compiled code does (`crates/verne/lower/specs/Lower.antt`)

`lower` keeps, for each enclosing loop, the label to continue at and the label to break to:

```
while_node go c (k ∷ body ∷ []) b =
  let top = new_label b in
  let ex = new_label top.1 in
  let rk = go c k (place top.0 ex.1) in
  let inner : Ctx = record { slots = Ctx.slots c; loops = (top.0, ex.0) ∷ Ctx.loops c; elem = Ctx.elem c; target = Ctx.target c;
    pos = Ctx.pos c; count = Ctx.count c } in
  let rb = go inner body (emit_ (l_gotoifnot rk.0 ex.0) rk.1) in
  (nothing_op, place ex.0 (emit_ (l_goto top.0) rb.1))

jump_node is_continue c b = elim (Ctx.loops c) [
  | [] ↦ unsupported b
  | l ∷ ls ↦ (nothing_op, emit_ (l_goto (cond is_continue l.0 l.1)) b)
]
```

## What is proved

`lower-refines` (`crates/verne/lower/proofs/Refine.antt:5038`): for a covered top-level statement, the
lowered code run by `eval_ir` ends as `reval` says, with the same process, for a value, a `return` or an
exception. A statement that `reval` ends with `broke`, `continued` or `starved` carries no claim. `while`
is covered when its condition is, and its body is under any pair of labels:

```
SuppWhile P c (k ∷ body ∷ []) = P c k × ((t e : ℕ) → P (loop_ctx c t e) body)
```

## Where Verne Core and Julia 1.14 part

Julia's column is `julia +1.14.0-rc1`, run on 2026-12-23. Verne's first, third and fourth rows were computed
in the kernel from the source bytes by `refl`: the third by both `reval` and `eval_ir`, the first and fourth
by `eval_ir`; for the first and third, a planted wrong answer (`1`, `42`) was refused. The rest are read off
the clauses above.

| Program | Julia 1.14 | Verne (`reval` and `eval_ir`) | Kind |
|---|---|---|---|
| `let i = 0, r = 0` / `while i < 2` / `i += 1; i == 2 && (r = t); t = i` | `UndefVarError: t` (local) | the same | agrees |
| `while 1; end` | `TypeError` | `type_error` | agrees |
| `while true; break _ 42; end` | `42` | `nothing` | **differs**: labels and values are dropped |
| `while true; break blk 42; end` | syntax error: not inside `@label blk` | `nothing` | **differs** |
| `for i in 1:2; while (break; true) end; println(i); end` | prints `1`, `2` | prints nothing | **differs**: `break` in a loop's condition or iterator leaves the wrong loop ([loop-conditions.md](loop-conditions.md), found later) |
| `break` at top level | syntax error | `unsupported` | limit |
| `while true; end` | runs forever | `starved` | limit (fuel) |

The first two differences come from one place: the parser reads 1.14's labelled forms (#366), but `jump_r` and
`jump_node` ignore a jump's arguments, so the label and the value are dropped without an error. Neither is a
counterexample to `lower-refines`: both semantics agree, and both disagree with Julia. A generated
"intentional differences" list would not have found it; only a differential test with labelled jumps would.

## Measured

- **Tested by:** one conformance program with `while`, `break` and `continue`
  (`tests/conformance/run/control_flow.jl`), one with them in `for` (`loops.jl`); the unit tests at
  `crates/verne/lower/src/lower_tests.rt:134-141`; and the random statements of
  `lowering_agrees_with_the_tree_evaluator` (`lower_tests.rt:481-534`), which draw unlabelled jumps only.
- **Size:** 39 lines of AnTT shown verbatim, from 3 files, in 127 lines. The AnTT needed
  glosses for `cond`, `elim`, `.0`/`.1`, record syntax, `Res` and labels: a page on reading AnTT would have
  to come first, once.
- **Cost:** about an hour by hand, most of it the two probes behind the last table, not the rendering.
