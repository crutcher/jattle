# RFC 12: Limits and profiles: Verne's own bounds as one record, set per target, hidden from Julia

*Draft, 2026-12-24, against `main` at `709e60e`. Not a decision. Asked for by the maintainer on #764's
review ("can we establish some form of environment option, outside the julia namespaced/visible
mechanics, but something we can configure (and prove properties of), but vary for different targets?").
Paths without a prefix are under `crates/verne/`.*

## Context

Verne is total: every function ends and never panics. So wherever Julia would recurse until the native
stack runs out, loop forever, or nest without end, Verne needs a bound. Today each bound is a constant
chosen where it was needed, with no common rule for its value, for what a program sees when it is
reached, or for how it may differ between the binary, the tests and a future target.

RFC 01 (honest outcomes) and RFC 02 (the machine) already treat Verne's own limits as outcomes no
program can catch, and RFC 01's review asks what the call-depth limit should be. This RFC gathers the
limits, so that their values, their outcomes and their theorems are stated once.

## Problem

1. **The values are scattered and arbitrary.** The parser's depth is 2,000 levels of its recursion in eight
   call sites; #764's curly depth is 16; the call depth is 100,000; four fuels have four values. None is
   derived from Julia's behaviour or from the target's resources, and nothing keeps them consistent: today
   a signature's type nests at most 16 deep in lowering, but the parser gives out at about 72.
2. **Julia has no such bounds, only its stack.** Julia 1.14.0-rc1 has no specified or designed limit on
   type nesting, expression nesting or call depth. What limits a program is the native stack, so the
   thresholds move with the stack's size and the expression's shape (below).
3. **Targets differ.** The `verne` binary runs a program on a 1 GiB stack; a test thread runs on 8 MiB;
   a future target (wasm, an embedded build) may have less. One constant can't fit all of them, and a
   constant fitted to the smallest refuses programs the largest could run.
4. **What a program sees at a bound isn't specified.** The parser reports a `ParseError` past its depth,
   where Julia parses or throws `StackOverflowError`; lowering reports "not supported"; eval throws a
   catchable `StackOverflowError` at 100,000 calls (RFC 01's open case).

## Evidence

**The limits in the code** (`main` at `709e60e`), by class:

| Limit | Value | Where | Class |
|---|---|---|---|
| Parse depth (levels of `parse_*` recursion) | 2,000 | `cli/src/lib.rt:34` (`DEPTH`), `syntax/matchers/src/tree.rt:24`, `ast/src/lib.rt:668`, `lower/src/lib.rt:1641`, five drivers | resource |
| Curly depth in a signature (#764) | 16 | `lower/src/lib.rt:919` (`CURLY_DEPTH`) | resource |
| Call depth | 100,000 | `eval/src/eval_ir.rt:343` (`DEPTH`, `spec.depth`, #663) | resource |
| Run fuel, the binary | 1,000,000 | `cli/src/lib.rt:37` (`FUEL`; RFC 02 proposes 2^62) | resource |
| Run fuel, the drivers and the tree evaluator | 100,000 and 1,000,000 | `eval/driver/src/main.rt:94`, `lower/driver/src/main.rt:92`, `lower/src/lib.rt:1710` | resource |
| Stack for a program's run | 1 GiB | `cli/src/lib.rt:347`, `cli/verne/src/main.rt:97`, `lower/driver/src/main.rt:62` | resource (the host's) |
| `BigFloat` decimal exponent | ±30,000 | `math/bigfloat/src/lib.rt:24` (`DECIMAL_LIMIT`, #253) | resource (an algorithm's cost) |
| Linearizing's and printing's fuel | 2^60 | `lower/src/linearize.rt:1461`, `eval/src/reflect.rt:564` | sufficiency |
| The type decision's fuel | `deep store`, `4 · deep store` | `types/specs/Atoms.antt:299`, `types/specs/Specific.antt:367` | sufficiency |
| Generators' and checkers' bounds | `MAX_LIMBS` 64, `TUPLE_DEPTH` 4, `check`'s 8,192 and 100,000 | `math/nat/testing`, `lower/testing`, `rattle/check` | tooling |

- **Resource limits** can be reached by a real program, and Julia's analogue is running out of a resource.
- **Sufficiency bounds** are never reached: they make a procedure provably total (the type decision's fuel
  is proved enough for every query).
- **Tooling bounds** belong to tests and generators.

**Julia 1.14.0-rc1's thresholds** (probed 2026-12-24 on this machine, 8 MiB stack, one process per
probe), for `f(x::Tuple{Tuple{…Int…}}) = 1`:

| Nesting depth | What Julia does |
|---|---|
| up to about 4,210 | parses, lowers and defines the method |
| about 4,210 to about 9,675 | parses; lowering throws `StackOverflowError` |
| over about 9,675 | parsing throws `StackOverflowError` |

The source has no limit on nesting: `jltypes.c` and `subtype.c` have none; the compiler's
`unionall_depth` and type-complexity limits only widen inference; `show.jl`'s `type_depth_limit` only
shortens a printed type. The one hard number, `subtype.c:290`'s 32,767, counts union choices, not nesting
(#1149). For calls, RFC 01's review found that 150,000 nested calls finish on 1.14, where Verne's 100,000
throws.

**Verne today** on the same shape: the parser stops at about 72 levels (each curly level costs it about
27 of its 2,000), with a `ParseError`.

## Proposal

1. **One record of limits.** A small crate (`crates/verne/limits`) holds `Limits`: one field for each
   resource limit above (parse depth, type nesting, call depth, run fuel, stack bytes, and later ones),
   with a spec record of the same fields. The spec functions take `Limits` (or the field they use), as
   they take a depth or a fuel today. Sufficiency bounds stay where they are, each with a theorem that it
   is never exhausted. Tooling bounds stay in their crates.
2. **Hidden from Julia.** No Julia binding reads or sets a limit; `Limits` isn't a Julia value and no
   program can observe it except by reaching it. Only the host chooses it (ADR 0002's thin host): the
   binary's `main`, a driver's, a test runner's.
3. **Profiles per target.** A profile is a named `Limits` value: `cli` (the binary, sized to its 1 GiB
   stack), `tests` (8 MiB threads), `difftest` (the drivers), and later ones such as `wasm`. A profile is
   chosen at build time, or by a host-only flag of the binary (`verne --profile=NAME FILE`, never visible
   to the program). The default profile of a target is the one its build names.
4. **Theorems, stated once:**
   - **Honest limits:** a run that reaches a limit ends with that limit's outcome, which no Julia `catch`
     sees (RFC 01), and nothing before it changes.
   - **Monotonicity:** if a run ends with a Julia outcome under `L`, it ends with the same outcome under
     every `L′ ≥ L` (field by field). So a larger target only turns limit outcomes into answers. Each
     component proves its own lemma: the parse is monotone in its depth, a run in its fuel and call depth.
   - **Each profile fits its target:** a checked fact about the profile's numbers, such as
     `stack_bytes ≥ call_depth · frame_bytes` (RFC 02 measured about 0.82 KB a waiting caller; `eval_ir.rt`
     assumes about 3 KB a level), so the limit is reached before the native stack is.
5. **What a program sees.** At a depth limit (parse, type nesting, calls), Verne reports Julia's own
   `StackOverflowError` text, which is what Julia shows past its stack, and the outcome stays uncatchable
   (RFC 01). At the fuel limit, Verne's own message (Julia has no analogue: it runs on). The SPEC states
   that where Julia's threshold depends on its stack, Verne's is the profile's, and conformance compares
   only below both.
6. **The values.** Each profile's depth limits cover at least Julia's working range on the same target:
   for `cli`, type nesting of 10,000 and more (Julia's parse overflows near 9,675 on 8 MiB) and a call
   depth above 150,000, as the 1 GiB stack allows; for `tests`, what an 8 MiB thread allows. A layer never
   bounds below the layer before it: lowering's type nesting is at least what the parser admits, so what
   parses lowers (#764's follow-up).

## Alternatives

- **Keep constants, raise them.** Cheapest, but nothing then keeps them consistent or fits them to a
  target, and every new bound repeats the question.
- **A Julia-visible setting** (an environment variable, `Base` option). Rejected by the brief: a program
  could then observe or change Verne's limits, and the spec would have to model it.
- **Match Julia's stack-dependent thresholds exactly.** Not possible: they move with the stack's size,
  the expression's shape and Julia's own build. Covering Julia's range, and comparing below both, is the
  attainable contract.
- **Unbounded recursion on a huge stack, no limits.** Not total, so not provable, and still a limit (the
  stack's), only an unhonest one.

## Experiment

1. **The record and one consumer** (needs a build): `Limits` with `parse_depth` and `type_depth`, the `cli`
   and `tests` profiles, threaded through `syntax::validate::parse_validated` and `lower`'s `curly_nodes`;
   the parse's monotonicity lemma. Measures the cost of threading a record through proved code.
2. **Raise the parser's depth** under the `cli` profile, and measure the stack each level of curly nesting
   costs Verne's parser on the 1 GiB thread, to set `stack_bytes`'s inequality for the parser too.
3. **Probe Julia's thresholds** for the other shapes (nested calls, blocks, unions) on 8 MiB and 1 GiB
   stacks, to set each profile's values from measurements.

## Decide by

- **The record and the rule "a layer never bounds below the layer before it":** before #1235 (`where` in
  lowering), which adds type expressions; #764's follow-up (curly depth tied to the parser's) is the
  stopgap.
- **What a program sees at a depth limit:** with RFC 01's depth-limit rule, before M8.
- **The fuel limit's message and the `cli` profile's fuel:** with RFC 02's fuel budget.

## Open questions

- Is `--profile` a flag of the binary at all, or only a build setting? A flag is easier to test; a build
  setting keeps the binary's behaviour one thing.
- Should a profile's limits be part of the program's theorem (`cli::session`'s pseudo-main) as parameters,
  or fixed constants of each build?
- Does the honest-limits theorem need RFC 01's `catchable` test first, or can it be stated over today's
  outcomes for the limits that already are uncatchable (fuel)?

## Related proposals

- **RFC 01** (honest outcomes): limits are never caught; its depth-limit case is decided here or there.
- **RFC 02** (the machine): the call depth, the frame cost per caller, and the CLI's fuel budget.
- **RFC 08** (fidelity charter): "the same as Julia" below both implementations' resource thresholds.
- **ADR 0002** (prove to a proxy at the boundary): the host chooses the profile.
- **#764**, **#108** (the parser's depth), **#663** (the call depth), **#664** and **#346** (fuel inside calls).
