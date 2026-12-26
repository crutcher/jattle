# Compile checked Julia word functions

Run from this folder. Use [the exporter setup](../unknown-inputs/README.md#run-it)
and Bazel. The first command goes from the Julia function name to the image,
plain equations, machine theorem and compiled crate.

```sh
(cd ../unknown-inputs && nice -n 19 bun flatten.ts --build s)
nice -n 19 env CHECK=1 bun tools/generate.ts Gcds S Power Pairs F G
nice -n 19 bazel build --jobs=2 :plain_rattle //docs/frontier/rfc02/plain-rattle/bench:calls
```

The second command compares every generated file with what the generator
would write. Omit `CHECK=1` to regenerate from existing AnTT modules. Supply
the whole list. The command writes one crate. The build checks the contracts,
loop invariants and termination arguments.

Run `nice -n 19 bun bench/measure.ts` to compare the four loops. Each engine
produces 24 rows. One warm pass and five timed passes use the same single
input per function for `gcds`, `s`, `power` and `pairs`. Each `power` row
reports only its last result. The benchmark omits `f` and `g`.

Pass Int64 values as their u64 bit patterns. Results use the same convention.
The `plain` clause witnesses success of the generated function on words.
The `machine` clause says that the Rattle function's return value is
exactly the one the top-level Julia call can return. See [the gcds
contract](specs/Gcds.antt). Each module imports `tracks` and uses `launched`
from the same proof that supplies the caller theorem. The compiler reads
plain equations and has no parser for machine proof steps.

A loop visit costs one fuel and at least one quiet machine move. A return
by move k supplies k fuel. [Steps](proofs/Steps.antt) proves the distance to
success decreases. For `gcds`, `gcds_ends` supplies a ghost budget for
`total_if` given a machine return. The subtraction loop can diverge on
unrestricted words. The other functions are total. Fuel has no runtime cost.

The compiler supports acyclic branches, one loop or two nested increasing
counters and the word expressions in [tools/plain.ts](tools/plain.ts).
A signed halving can become unsigned division when the proof discharges
the sign test. Heap operations, exceptions, compact Base arithmetic and
open callee or statement cuts are outside this compiler. The proof starts at
the exported image and covers quiet execution at its final world.
Julia lowering, export and native compilation are outside the proof.
