# RFC 05 review: experiment files

These are scratch files for [RFC 05](../../rfcs/05-stage-b-types.md)'s reviews. Everything here runs on Julia
1.14.0-rc1 and needs no build. Run each command from this folder:

```bash
nice -n 19 taskset -c 16-31 julia +1.14.0-rc1 -O1 --startup-file=no table.jl
```

**Notes**

| File | What it says |
|---|---|
| [gives-up.md](gives-up.md) | Every place where rc1's `<:` takes a shortcut or stops looking, how often real types meet it, and what Verne does there |
| [new-bugs.md](new-bugs.md) | Fifteen bug candidates found on the way, thirteen in `<:` and two in dispatch, and new forms of #540, #579 and #598. Filed as #1137 to #1151 |
| [meet-regression.md](meet-regression.md) | #915: cause, first bad commit, versions, how often |

**Scripts and results**

| File | What it is |
|---|---|
| `table.jl` | Reruns every row of the RFC's rc1 evidence table |
| `identity.jl` | Shows that rc1's `<:` answer can depend on which of two `===` unions a bound holds (`var_gt`'s `bb->lb == a`) |
| `sysimage-spellings.jl` | Lists cached instantiations whose parameters have another `==` spelling, and shows that Base's system image fixes which spelling prints |
| `probes-rerun.txt` | Output of the types report's probes `x`, `v`, `w`, `u`, `z` and `d` rerun on rc1 |
| `model.jl` | A reference model of rc1's `<:` and of its static parameters (module `SubModel`), following `subtype.c` function by function. `msub(a, b)` is the answer, `msub_env` adds the environment, `dispatch_env` is what a call's method sees, and `verdict(a, b; budget)` is the three-valued answer. `FEATURES` has the switches: on is rc1, off is the alternative. `PROPOSED` lists those that the RFC turns off |
| `inclusion.jl` | Set inclusion for types without variables, as `types` decides it, with applied types. Part of the model |
| `difftest.jl` | Compares `model.jl` with rc1's `<:` on every ordered pair of a universe: `sig`, `deep:<seed>`, `wide:<seed>`, `vararg:<seed>` or `typ:<seed>`. Add `ablate` to switch each feature off in turn |
| `harvest.jl` | Runs rc1's own `test/subtype.jl`, `test/specificity.jl` or `test/core.jl` (read at the tag from the Julia checkout that `JULIA_SRC` names), records every `<:`-style query, and measures the distinct ones as `measure.jl` does. Add `ablate` as above |
| `fastpath.jl` | Checks whether rc1's release-build fast path (`jl_obvious_subtype`) changes any answer on a universe |
| `envtest.jl` | Compares the model's environments with `jl_subtype_env`'s on a universe |
| `sparamtest.jl` | Makes methods that return their static parameters, calls them, and compares with the model |
| `measure.jl` | For one corpus: the model against rc1, how often each shortcut is met, what each alternative changes, and what the RFC's spec changes. As a script, on one pair in ten of a universe |
| `realtypes.jl` | The corpora from rc1's method tables: `sigs`, `unions`, `calls`, `casts` |
| `oracle.jl` | A sketch of an oracle for open types: on a universe, on the held-out `cases`, or on compiled `calls`; `certificates` checks the environments of compiled calls |
| `valuetest.jl` | The RFC's spec, or rc1, against values: a yes is wrong if the left side has a value that the right side lacks |
| `calltest.jl` | Random functions of one method: does the spec accept the calls that rc1 runs? |
| `builds.jl` | rc1, another Julia build and the RFC's spec against each other, on every pair of the random universes |
| `heldout/cases.jl` | 38 queries around the known bugs, with right answers and their checks. With the argument `julia` it runs on any version from 1.10 |
| `heldout/generators.jl` | Random queries where the bugs are, each judged by an oracle. `tuples` and `kinds` need the driver of `types` (`bazel build //crates/verne/types/driver:types_driver_unproved`), named by `DRIVER` |
| `new-bugs.jl` | The new candidates by their effect in plain code, on any version. Its arguments `crash` and `counter` end the process |
| `specificity.jl` | A reference model of rc1's `jl_type_morespecific`, on top of `model.jl`: `more_specific(a, b)` |
| `mstest.jl`, `mstest-arrays.jl` | Compare it with rc1, and with specificity over the RFC's `<:` |
| `specific.jl` | How rc1 orders its own method pairs: by `<:`, or by the further rules of specificity |
| `slow.jl` | The time of two shapes without a limit, and of the model |
| `identity-bounds.jl` | Which pointer comparisons need bounds that nothing satisfies |
| `versions.jl` | The two representation-dependent answers, to run on several Julia versions |
| `results.txt` | The first pass's difftest runs |
| `results-followup.txt` | The follow-up's held-out runs, fast-path checks and the harvest |
| `results-phase2.txt` | The second phase: every run behind the RFC's numbers, on rc1 and on two patched builds |

For example, `difftest.jl wide:3` checks one held-out universe, and `difftest.jl deep:7 ablate` reruns one ablation.
Each universe has about 490,000 pairs. Most scripts take a part as their second argument (`realtypes.jl sigs 3/10`),
so that the parts can run at the same time. A start costs about ten seconds of compiling, and most parts a minute
or two on a quiet machine.
