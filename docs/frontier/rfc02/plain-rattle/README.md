# Julia loops as proved Rattle functions

**Proved** for `gcds`, `s`, `power` and `pairs` in [src/lib.rt](src/lib.rt) and [proofs](proofs).
Pass Julia Int64 values as their u64 bit patterns. Results use the same convention.
Each `plain` clause gives a witness of success of the original `unknown.*.plain`.
Each `machine` clause says exactly which value the top-level Julia call can return.

**Proved** in [specs/Gcds.antt](specs/Gcds.antt) and [specs/Return.antt](specs/Return.antt).
A loop visit costs one fuel and takes at least one quiet machine move.
If the machine returns in k moves then k fuel suffices. The converse needs no time bound.
`gcds_ends` gives the ghost budget for `total_if`. A caller can use zero for partial correctness.
[Steps.antt](proofs/Steps.antt) proves the distance to first success decreases.
The other three functions are total. No function counts fuel at runtime.

**Read** [the image limitation](../unknown-inputs/README.md#theorems-for-all-inputs) at lines 18–19.
These are quiet calls in the exported image. The proof starts after Julia lowering and export.
The generator reads the equations and path signatures printed by `flatten.ts`.
It handles word arithmetic, tests and one loop or two nested increasing counters.
It recognises the signed halving formula. The checker must justify unsigned division.
The shared files are `specs/Fuel.antt`, `specs/Return.antt` and `proofs/Steps.antt`.
Regenerate the others by omitting `CHECK=1`. A successful build checks the emitted claims.

**Ran** the build and timer. Reproduce from this directory for raw times and medians.
Set `JULIA` to the rc1 executable if it is outside the default installation.

```sh
nice -n 19 env CHECK=1 bun tools/generate.ts Gcds S Power Pairs
nice -n 19 bazel build --jobs=2 :plain_rattle //docs/frontier/rfc02/plain-rattle/bench:calls
nice -n 19 bun bench/measure.ts
```
