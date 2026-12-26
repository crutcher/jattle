# Switching engines at a stack frame

[`jump::run`](src/lib.rt) runs the [stackless interpreter](../stackless)
with two compiled loops. It takes the same machine, log and move budget
as `stackless::run`. Both have this contract.

```rattle
ensures { P.Report s.old log.now budget s.new result }
```

The count is in Julia definition moves. The state includes every frame,
slot and SSA cell, even cells the program never reads again.

## Build, test and time

From this directory, with the repository toolchain on x86-64 Linux, run

```sh
nice -n 19 bazel test --jobs=2 //docs/frontier/rfc02/jump/... //docs/frontier/rfc02/stackless/...
nice -n 19 bazel build --jobs=2 :jump //docs/frontier/rfc02/jump/bench //docs/frontier/rfc02/plain-rattle/bench:calls
nice -n 19 bun bench/measure.ts
```

[The tests](src/tests.rt) compare counts, reasons and checkpoint bytes.
They sweep budgets 0 through 511 for `s(20)` and `gcds(89,55)`, plus 1
through 511 for `gcds(0,5)`, which keeps subtracting zero. At budget zero
the two-argument call has no checkpoint tag. That test compares its fields
directly. These are serialized machine states. Native padding and vector
capacities have no meaning here.

The timer checks counts and results, writes raw rows to stdout and prints
medians to stderr. It times three full interpreted sums. For the shorter
cases it runs five batches, each with a warmup and five samples. The OSR
time includes interpreting the first 1,000 rounds. The one-round cost
includes the loop, handoff, one addition and frame restoration. The
`unmetered` control retains the same subtraction operands as the compiled
kernel. Compare it with `gcds` to estimate the cost of charging moves.
That comparison includes the driver's fixed costs and uses one long
left-subtraction path. The separate `plain_*` controls keep only the result.

## The compiler interface in ten lines

1. Take a machine representing state s, log l, cursor n and allowance b.
2. Terminate safely on every admitted input.
3. Establish any entry assumptions, checking them at runtime if needed.
4. Return a move count k and a machine representing state t.
5. Show `k ≤ b`. Counts are natural numbers.
6. Let `span l n k` be the next k entries, including default quiet entries.
7. Show `t ≡ run ours (span l n k) s` for the whole definition state.
8. This applies on every exit, including a failed guard.
9. A zero count therefore leaves the state intact.
10. Advance by k, or try one ordinary move on zero.

[Segment and resume](specs/Interface.antt) give the two obligations and
the proof that they preserve the prefix invariant. The driver needs no
information about image layout or where a block stops. This adapter
interprets the explicit log. In the quiet tail it tries `jump::jump`,
whose [local rules](specs/Rule.antt) allow arbitrary stacks below the
current frame and arbitrary heap contents. The executable machine has
a fixed initial heap, one task and a fixed image. The paths use that
image's definitions. The [other export](../unknown-inputs) differs, so
only its generic arithmetic, log, cell and step helpers are reused.

[Agreement](specs/Agreement.antt) shows state equality for every budget
when both runs finish or exhaust that budget. A finished state survives
extra moves. The [report](../stackless/basis/src/Prefix.antt) permits
waiting and refusal. It does not guarantee coverage, identical stopping
counts or a particular checkpoint encoding. Lowering, image export and
the Rattle compiler remain outside these proofs.

## Installing another table

[Table](src/lib.rt) requires an `Action` for every frame and allowance.
Use `run_with` or `jump_with` with a table that meets this contract. The
original `run` and `jump` select the two hand-written examples.

The general driver `drive` takes an `Engine`. Its state projection must
work for both a bounded block and a single tick. One prefix proof then
serves the frame table and other representations, including the
read-only heap adapter in [emit](../emit).

## Entering and leaving

Both methods reach pc 3 after dispatch and two assignments.
The interpreter can reach the same entry after any number of rounds.

* [s](src/sum.rt) takes `min(n, remaining / 24)` full rounds for a
  positive signed counter. The [proof](specs/Sum.antt) shows why saving
  the last round's inputs is enough to restore all changed SSA cells.
  A partial round runs in the interpreter. When n reaches zero, the
  compiled path ends at the head. The interpreter handles the false
  test and returns in 12 moves.
* [gcds](src/gcds.rt) reserves 36 moves before either subtraction. It
  charges 36 on the left and 35 on the right. Each site remembers its
  own last operands. [The exit proof](specs/Gcds.antt) accounts for 17
  moves to pc 24, then one to return. `stackless::apply` keeps the final
  frame at top level or writes into the caller and pops the callee.
  If the caller cannot take the result, the state stays at pc 24.

For on-stack replacement, call `stackless::run` on `s` for 24,003 moves,
then pass the same machine and the remaining allowance to `jump::run`.
The tests also construct two resume points as data. One puts `gcds` at
a binary call site with a suspended caller. The other has a Bool
accumulator at an exiting `s` head. The type guard declines and the
interpreter returns the Bool. Neither example claims that normal entry
creates that frame. Actual mid-loop redefinition would require mutable
definitions, a visible world change and a guard on the selected methods.

## What a compiler would emit

These loops are handwritten. A path enumerator like
[flatten.ts](../unknown-inputs/flatten.ts) could emit entry tests,
word operations, path lengths and reduction proofs. Record the last
writer of each changed cell on each path, including conditional writes.
Emit the stores and their equations together. The choice of how to
compress those records, the loop invariant and the proof that each
exit reconstructs the right frame are the main remaining design work.

| Per function | Rattle | Specification and path proofs | Loop invariant and goal proofs | Total |
|---|---:|---:|---:|---:|
| s | 51 | 80 | 20 | 151 |
| gcds | 111 | 167 | 34 | 312 |

These counts include comments and blanks in each function's source and
specification files. They include the matching definitions in
[Invariants](proofs/Invariants.antt) and [Lib](proofs/Lib.antt).
Shared code and tests are excluded. A first generator could target the
stores and path proofs, about 36 lines for `s` (source 9–21 and spec
16–38) and 116 for `gcds` (source 10–62 and spec 19–81).
