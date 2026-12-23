# RFC 10 review: experiment files

What the review of [RFC 10](../../rfcs/10-performance-runway.md) ran on 2026-12-23, against `7f00e9a`; a
follow-up the same day measured stage 1 and swept per-call cost, and rechecked the dispatch cost at
`b7dd902`.
Every timing ran under `nice -n 19 taskset -c 16-31` on a shared machine (load average 5–16 during
the runs; each results file records it at its start and end).

## The binaries

| Label in the results | What it is | Built from |
|---|---|---|
| `base` | The shipped binary, `bazel-bin/crates/verne/cli/verne/verne` in the main checkout (sha256 `a4740840…`), proved, dev level | `7f00e9a`; the review's own proved build of `:verne` is bit-identical |
| `proved-o3` | `:verne.o3`, proved, `o3 = True` | spike `b58c030` (original code) |
| `dev-unproved`, `o3-unproved` | `:verne_unproved`, `:verne_o3_unproved` | spike `b58c030` (original code) |
| `dev-reorder`, `o3-reorder` | the same targets, `base_name` recognising a builtin's function first | spike `493117c` |
| `dev-hoist`, `o3-hoist` | the same, and dispatch computing the store's `bound` once per call | spike `37d4d7e` |
| `o3w-hoist` | `:verne_o3w_unproved`, `o3 = True` and `whole_program = True` | spike `acab2ae` (on `37d4d7e`) |
| `jmin` | `~/.juliaup/bin/julia +1.14.0-rc1 --startup-file=no --compile=min` | |
| `o3-index`, `dev-hoist`, `dev-index2`, `o3-index2` | follow-up, stage 1: `:verne_o3_unproved` with the store's index; then `:verne_unproved` and `:verne_o3_unproved` with both indexes | spikes `c961b68`, `12af84d` (on `37d4d7e`); each rebuilt bit-identical from its commit |
| `main-base`, `main-hoist` | follow-up: the shipped binary at `b7dd902`, proved, dev level; and `:verne_unproved` there with `37d4d7e`'s hoist applied | `b7dd902` (`main` after #825), built from a clean export |

The spikes are separate commits on `review/rfc-10`, titled `spike: ...`; none is for `main`.

## Files

- `bench.sh LABEL BINARY RUNS [programs]`: one line per run (wall, user, sys seconds, max RSS, exit code,
  first output line). Programs are looked up in `../../research/probes/perf/`.
- `samp.sh BINARY PROGRAM OUT`: the gdb sampler (`perf` is blocked here), with the binary as an argument;
  aggregate with `../../research/probes/perf/agg.py OUT`.
- `conf.sh A B DIR`: runs every `.jl` in `DIR` under two binaries and counts differences in output and
  exit code. Each spike was run over `tests/conformance/run` (70 programs): no difference.
- `summ.py FILES`: median and range per binary and program.
- `probes/gen.py`: writes the program-size probes the review added (many functions, abstract types,
  globals; longer variants for sampling). `probes/qf05.jl` is quick fix 05's loop with `@N@` for the size;
  `probes/top_for.jl` a top-level `for`; `probes/vals.jl` reads builtins and types as values (the reorder
  must keep `Int64`, `Float64` and `Bool` as types); `probes/world.jl` the world-age probe.
- `results/timing_*.txt`: raw runs. `final` interleaves all binaries over five rounds (load 15–16).
  `size`, `sizeh`: the program-size probes on `base`, `o3-reorder` and `o3-hoist`.
- `results/proved_build_actions.txt`: action times of the cold proved build of `:verne` and `:verne.o3`
  (4.4 minutes wall; the verdicts took 5.3 s at dev level and 5.6 s at O3).
- Follow-up: `probes/slice_a.py` is RFC 07's review's generator of slice-A-shaped programs (copied from
  `review/rfc-07`), with a variant without the 20 calls at the end and `a_quad` (4× `a3k`) added; every
  program regenerates byte-identical to the ones timed. `slice.sh` times them interleaved and
  `summ_slice.py` summarises (`results/timing_slice.txt`, load 1.7–6.6). `sweep.sh` runs the
  many-functions sweep on `probes/gen.py`'s `sw_K_N.jl` and `summ_sweep.py` gives per-call costs
  (`results/timing_sweep.txt`). `results/timing_main.txt`: the 2,000-function probe at `b7dd902`.
- `samples/*.agg.txt`: gdb profiles (`agg.py` output; raw backtraces not kept): the shipped binary on
  collatz and nested, the reordered binary on collatz, and on the 2,000-struct and 1,000-function probes.
  Follow-up: the shipped binary on `a_dbl` with and without its calls (`s_base_adbl_*`), and the
  store-indexed O3 binary on `a_quad` without calls (`s_o3index_aquad_nocall`; O3 stacks are mostly
  unresolved, so only its self times are useful).
