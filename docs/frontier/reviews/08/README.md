# RFC 08 review: experiment files

Scripts and small outputs behind the review of `../../rfcs/08-fidelity-charter.md` (2026-12-23). All
runs: Ryzen 9 5950X (Zen 3: AVX2 and FMA, no AVX-512), at `nice -n 19 taskset -c 16-31`. Julia builds:
`julia +1.14.0-rc1` (through juliaup; the reference), 1.12.6, and the 2026-12-23 nightly
(1.15.0-DEV.1397, commit `14085d322fc`, the build the fidelity report used). Large outputs (the 164 MB libm sweeps, the 10^6 `pow` inputs) stay in the session
scratchpad; each script regenerates them.

| File | What it does | Output |
|---|---|---|
| `drift.sh` | Piece 3: the drift run over all 434 conformance programs whose expectations `regenerate.sh` writes (the research probe covered 106) | `out/drift/*.txt` |
| `julia-versions.md` | Piece 3: the ledger, seeded from those runs | — |
| `reductions.jl`, `run_reductions.sh`, `analyse_reductions.py` | Piece 1: `sum`, `prod`, `mapreduce`, `maximum` and a user `@simd` loop on 48 vectors, under eight command lines, against a sequential model of Julia's pairwise algorithm | `out/reductions_summary.txt` |
| `run_probes.sh`, `probes/{floats,dicts,closures,io}.jl` | Piece 1: float, `Dict`, closure and stdout/stderr probes under ten command lines and versions | `out/probes/<label>/` |
| `compare_sweeps.py` | Rechecks the fidelity report's sweep counts, comparing bit patterns as integers | `out/sweeps.txt` |
| `probes/typehash.jl` | Piece 4: `hash` and `objectid` of symbols, types and structs, in `Main` and in two modules, across sessions | `out/typehash/` |
| `pow_model.py`, `pow_julia.jl` | Piece 2: an exact model of `^(::Float64, ::Integer)` from the intrinsic set, difftested on 10^6 inputs | `out/pow_check.txt`, `out/pow_default_vs_x86-64.txt` |
| `run_misc.sh`, `probes/{pow_literal,muladd_modes,nan_fma,pow_copies,pow_sites,pow_accuracy,rounding}.jl` | The smaller checks: `muladd` per command line, NaN payloads through `fma`, which `muladd` sites rc1 fuses, accuracy against MPFR | `out/misc.txt` |
| `modes06.jl` | Follow-up item 1: RFC 06's 152 cases and 200 held-out ones (`corpus.txt`, `random_corpus.txt` on `review/rfc-06`) under the default, `-O1`, `-O0` and `--compile=min` | `out/modes06.txt` |
| `typehash_probe.jl`, `typehash_model.py`, `typehash_modules.jl` | Follow-up item 2: rc1's `objectid` and `hash` of types, instances and modules, and type-keyed `Dict` order, recomputed in Python from the C recipe and each module's build id; the count of image modules that declare a type | `out/typehash/probe-*.txt`, `out/typehash/model.txt` |
| `exp_julia.jl`, `exp_model.py`, `fusion-map.md` | Follow-up item 3: rc1's `exp` on 10^6 inputs and its 256-entry table; an exact model of `exp_impl` with each of its seven `muladd` sites switchable, searched over all 128 choices; the fusion map for `exp` and `pow_body` | `out/exp_table.txt`, `out/exp_search.txt`, `out/exp_search_x86-64.txt`, `out/pow_sites.txt` |
| `julia-versions.md` (follow-up) | Follow-up item 6: every row's upstream change; the lowering rows split by rerunning their programs under rc1 with `JULIA_USE_FLISP_LOWERING=true`; the upstream-bug table from the patch set's reproducers, rerun on rc1 and the patched build | `out/flisp_lowering.txt` |
| `pow_verne.jl`, `pow_verne.py` | Follow-up item 5: `pow_body` in the subset `verne` runs; IR statements per call from the fuel threshold (in one frame, since a callee gets fresh fuel), and CPU time of 10^4 calls | `out/pow_verne.txt` |
| `pow/`, `plants-pow.json` | Follow-up item 4: the crate `pow08`, Julia's `x^n` for `Float64` proved equal to a transcription of `pow.jl` over RattleIeee ([pow/README.md](pow/README.md)); its driver `pow/run`; the 20 bugs planted to see the build refuse each claim | `out/pow_spike.txt`, `out/plants_pow.txt` |
| `pow-inv.md`, `probes/pow_inv.jl` | Catch-up: a literal `x^-1` against `x^n` at `n = -1`, on six Julias; a Julia-bug candidate, not filed | `out/pow_inv.txt` |
| `probes/pow917.jl`, `probes/pow_ranges.jl` | Catch-up: #917's fix, on the patched build and evaluated into rc1, against the model with every site fused; how far `x^n` is from the nearest `Float64` by the range of the result | `out/catchup.txt` |
| `julia-versions.md` (catch-up) | The upstream-bug table brought level with #245; every reproducer on 1.13.5, rc1, the nightly and the patched build; the corpus at `-O1` and on the patched build | `out/catchup.txt` |

To rerun everything (about 15 minutes on a loaded machine, apart from the SSE2 run of `p4.jl`). The scripts run `julia
+1.14.0-rc1` through juliaup unless `JULIA_RC1` names another; `run_probes.sh` also needs `JULIA_NIGHTLY` (the
2026-12-23 nightly) and `JULIA_1_12` (1.12.6):

```bash
S=$(mktemp -d); R=docs/frontier/reviews/08
$R/run_reductions.sh $S/red && python3 -I $R/analyse_reductions.py $S/red
JULIA_NIGHTLY=/path/to/nightly/julia JULIA_1_12=/path/to/julia-1.12.6 $R/run_probes.sh $S/probes
OUT=$S/drift JOBS=6 $R/drift.sh rc1 nice -n 19 taskset -c 16-31 julia +1.14.0-rc1
python3 -I $R/pow_model.py gen 1000000 793 > $S/in.txt
julia +1.14.0-rc1 --startup-file=no $R/pow_julia.jl $S/in.txt > $S/out.txt
python3 -I $R/pow_model.py check $S/out.txt --sites LE --jobs 8    # 0 mismatches
python3 -I $R/pow_model.py check $S/out.txt --sites LEF --jobs 8   # the RFC's muladd = fma: 128,078
$R/run_misc.sh $S/misc
```

The follow-up's runs (2026-12-23, same machine and builds; `JULIA` is the juliaup launcher):

```bash
S=$(mktemp -d); R=docs/frontier/reviews/08
git show review/rfc-06:docs/frontier/reviews/06/corpus.txt > $S/corpus.txt
git show review/rfc-06:docs/frontier/reviews/06/random_corpus.txt > $S/random_corpus.txt
julia +1.14.0-rc1 --startup-file=no $R/modes06.jl $S/corpus.txt $S/random_corpus.txt
for i in 1 2 3; do julia +1.14.0-rc1 --startup-file=no $R/typehash_probe.jl > $S/th$i.txt; done
python3 -I $R/typehash_model.py $S/th1.txt $S/th2.txt $S/th3.txt                 # 89 of 89, each
git show review/rfc-09:docs/frontier/reviews/09/probes/typehash.out > $S/rfc09.out
python3 -I $R/typehash_model.py --rfc09 $S/rfc09.out                              # 16 of 16, each build
python3 -I $R/pow_model.py check $S/out.txt --sites E --jobs 8     # L unfused: 0 mismatches
python3 -I $R/pow_model.py check $S/out.txt --sites L --jobs 8     # E unfused: 0
python3 -I $R/exp_model.py gen 1000000 793 > $S/exp_in.txt
julia +1.14.0-rc1 --startup-file=no $R/exp_julia.jl $S/exp_in.txt > $S/exp_out.txt
julia +1.14.0-rc1 --startup-file=no -C x86-64 $R/exp_julia.jl $S/exp_in.txt > $S/exp_x86.txt
julia +1.14.0-rc1 --startup-file=no $R/exp_julia.jl table > $S/table.txt     # = out/exp_table.txt
python3 -I $R/exp_model.py search $S/exp_out.txt $S/table.txt --jobs 8   # every site fused: 0
python3 -I $R/exp_model.py search $S/exp_x86.txt $S/table.txt --jobs 8   # none fused: 0
bazel build //crates/verne/cli/verne
TMPDIR=$S python3 -I $R/pow_verne.py bazel-bin/crates/verne/cli/verne/verne   # 686 and 1,181 statements
bazel build //$R/pow/... && bazel test //$R/pow:pow08_test
bazel-bin/$R/pow/run/pow08_run_unproved < $S/in.txt | cmp - $S/out.txt        # identical
tools/python/plant.py $R/plants-pow.json                                         # 20 caught
```

The catch-up's runs (2026-12-23, a few minutes; `PATCHED` is a build of `verne/1.14-patches`):

```bash
S=$(mktemp -d); R=docs/frontier/reviews/08
julia +1.14.0-rc1 --startup-file=no $R/probes/pow_inv.jl                              # 247 of 10^6
julia +1.14.0-rc1 --startup-file=no $R/probes/pow_ranges.jl 60000
python3 -I $R/pow_model.py gen 1000000 793 > $S/in.txt
$PATCHED --startup-file=no $R/pow_julia.jl $S/in.txt > $S/out917.txt      # or rc1 with -L $R/probes/pow917.jl
python3 -I $R/pow_model.py check $S/out917.txt --sites LEF --jobs 8                   # every site fused: 0
OUT=$S/drift JOBS=6 $R/drift.sh rc1-O1 julia +1.14.0-rc1 -O1                          # 0 of 462
OUT=$S/drift JOBS=6 $R/drift.sh patched $PATCHED                                      # 6 of 462
```
