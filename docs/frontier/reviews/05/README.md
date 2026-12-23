# RFC 05 review: experiment files

These are scratch files for [RFC 05](../../rfcs/05-stage-b-types.md)'s review. Everything here runs on Julia
1.14.0-rc1 and needs no build. Run each command from this folder:

```bash
nice -n 19 taskset -c 16-31 ~/.juliaup/bin/julia +1.14.0-rc1 --startup-file=no table.jl
```

| File | What it is |
|---|---|
| `table.jl` | Reruns every row of the RFC's rc1 evidence table |
| `identity.jl` | Shows that rc1's `<:` answer can depend on which of two `===` unions a bound holds (`var_gt`'s `bb->lb == a`) |
| `sysimage-spellings.jl` | Lists cached instantiations whose parameters have another `==` spelling, and shows that Base's system image fixes which spelling prints |
| `probes-rerun.txt` | Output of the types report's probes `x`, `v`, `w`, `u`, `z` and `d` rerun on rc1 |
| `model.jl` | Spike 1: a reference model of rc1's `<:` (module `SubModel`, `msub(a, b)`), following `subtype.c` function by function, with 27 feature switches in `FEATURES`. Covers `Vararg`, `Type{}`, kinds, values and `jl_obvious_subtype` since the follow-up |
| `difftest.jl` | Compares `model.jl` with rc1's `<:` on every ordered pair of a universe: `sig`, `deep:<seed>`, `wide:<seed>`, `vararg:<seed>` or `typ:<seed>`. Add `ablate` to switch each feature off in turn |
| `harvest.jl` | Runs rc1's own `test/subtype.jl` (read from the Julia checkout at the tag), records every `<:`-style query, and compares the model on the 125,868 distinct pairs. Add `ablate` as above |
| `fastpath.jl` | Checks whether rc1's release-build fast path (`jl_obvious_subtype`) changes any answer on a universe |
| `versions.jl` | The two representation-dependent answers, to run on several Julia versions |
| `results.txt` | The first pass's difftest runs |
| `results-followup.txt` | The follow-up's held-out runs, fast-path checks and the harvest |

For example, `difftest.jl wide:3` checks one held-out universe, and `difftest.jl deep:7 ablate` reruns
one ablation. Each universe has about 490,000 pairs. The model takes from 10 s (`sig`) to about 95 s
(`typ`) per universe, and an ablation reruns it once per switch.
