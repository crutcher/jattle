# A1: is the machine fast enough to be the default?

Spike for RFC 02 (#921), 2026-12-25. The brief is A1 in `docs/frontier/rfcs/02-spikes.md` on `spike/rfc02-together`.

**Verdict:** LOOP-PENDING

## Against the forecast

Median user time. The machine is `verne --machine`, the recursion is `verne`, both the shipped, proved binary of
`b33144ae`; `main` is `59866b01`.

| Program | Forecast, machine / recursion | machine / recursion | recursion again / recursion (noise) | recursion / `main` (streaming; forecast 1.00–1.03) | Peak MB, machine / recursion |
|---|---|---|---|---|---|
| `fib(27)` | 1.00–1.10 | **0.98** (below the band) | 1.000 | 0.99 | 1.5 / 1.5 |
| plain loop | 0.97–1.05 | LOOP-PENDING | | | |
| `d(90000)` | 0.70–0.95, a quarter of the memory | **0.93**, 0.21 of the memory | 1.007 | 0.99 | 74 / 357 |
| 100,000 `println`s to a file | 1.00–1.15 | **1.07** | 1.014 | 1.00 | 1.5 / 15 |
| `tests/conformance/run`, 141 programs, one sum | 0.98–1.03 | **0.97** (below the band) | 1.004 | 1.00 | 68 / 224 (the largest program) |
| time to the first byte | under 50 ms against about 2 s | **2.3 ms against 2,027 ms** | 2,075 ms | `main`: 2,053 ms | |

**Noise:** the two runs of the recursion differ by 0.0 to 1.4% in the four ratio rows measured first.

**The rule was changed mid-run, by the coordinating session:** a batch counts if the two identical runs of the
recursion agree within 3%, and the load is written beside it but discards nothing, because the brief's "load at most
4" was stricter than napes's own rule (about 12, and soft) and other agents had started runs; `fib`, `d`, `println`
and conformance pass both rules (load 1.2 to 3.3 at both ends), and the first byte passes only the new one (load 3.3,
then 4.6; its two recursion runs are 2.4% apart, by the whole run's time, since no user time was taken for it).

Every arm and run printed the same: stdout, stderr and exit status.

## All the runs

`user` is what the brief decides by. `d` spends less system time on the machine too (0.01 s against 0.07 s), so its
ratio of user and system time together is 0.84.

| Program | Arm | Runs | User s, median | min | middle half | sys s, median | wall s, median | Peak MB |
|---|---|---|---|---|---|---|---|---|
| fib | machine | 21 | 3.307 | 3.273 | 3.294–3.319 | 0.001 | 3.309 | 1.5 |
| fib | recursion | 21 | 3.383 | 3.332 | 3.371–3.396 | 0.000 | 3.384 | 1.5 |
| fib | again | 21 | 3.384 | 3.337 | 3.368–3.438 | 0.001 | 3.385 | 1.5 |
| fib | main | 21 | 3.419 | 3.384 | 3.402–3.431 | 0.001 | 3.420 | 1.5 |
| deep | machine | 21 | 0.539 | 0.531 | 0.537–0.546 | 0.009 | 0.551 | 73.9 |
| deep | recursion | 21 | 0.581 | 0.565 | 0.577–0.587 | 0.072 | 0.655 | 357.2 |
| deep | again | 21 | 0.585 | 0.561 | 0.575–0.589 | 0.067 | 0.651 | 357.2 |
| deep | main | 21 | 0.589 | 0.570 | 0.581–0.593 | 0.070 | 0.653 | 357.2 |
| prints | machine | 21 | 0.645 | 0.622 | 0.641–0.655 | 0.077 | 0.723 | 1.5 |
| prints | recursion | 21 | 0.601 | 0.583 | 0.595–0.606 | 0.071 | 0.672 | 14.9 |
| prints | again | 21 | 0.609 | 0.598 | 0.604–0.612 | 0.071 | 0.679 | 14.9 |
| prints | main | 21 | 0.603 | 0.582 | 0.597–0.608 | 0.067 | 0.671 | 14.8 |
| conformance | machine | 21 | 1.452 | 1.402 | 1.419–1.465 | 0.060 | 1.528 | 67.7 |
| conformance | recursion | 21 | 1.492 | 1.450 | 1.476–1.523 | 0.095 | 1.605 | 224.0 |
| conformance | again | 21 | 1.499 | 1.449 | 1.473–1.524 | 0.096 | 1.614 | 224.0 |
| conformance | main | 21 | 1.500 | 1.459 | 1.479–1.523 | 0.100 | 1.611 | 224.0 |

| Program | Forecast | machine / recursion | recursion again / recursion (noise) | recursion / main (streaming) | peak memory, machine / recursion |
|---|---|---|---|---|---|
| fib | 1.00–1.10 | 0.978 | 1.000 | 0.989 | 1.00 |
| deep | 0.70–0.95 | 0.929 | 1.007 | 0.985 | 0.21 |
| prints | 1.00–1.15 | 1.074 | 1.014 | 0.997 | 0.10 |
| conformance | 0.98–1.03 | 0.973 | 1.004 | 0.995 | 0.30 |
| geometric mean | | 0.987 | 1.006 | 0.992 | |

| First byte | Runs | ms, median | min | middle half | whole run s, median |
|---|---|---|---|---|---|
| machine | 15 | 2.3 | 1.9 | 2.1–2.5 | 2.06 |
| recursion | 15 | 2027.3 | 1975.4 | 2004.6–2054.7 | 2.03 |
| again | 15 | 2075.1 | 2007.5 | 2038.8–2126.6 | 2.08 |
| main | 15 | 2053.0 | 2008.3 | 2025.8–2120.0 | 2.05 |

fib: every arm and run printed the same
deep: every arm and run printed the same
prints: every arm and run printed the same
conformance: every arm and run printed the same
first_byte: every arm and run printed the same

Raw runs, with `uptime` beside each batch, are in [results/raw.txt](results/raw.txt).

## The profile

**`perf` was skipped: it is refused without sudo** (`kernel.perf_event_paranoid` is 4). What is below comes from two
other ways that need no privilege, each tracing only a child of its own:

- [sample.py](sample.py): self time. Every 2 ms it stops the running thread and reads its instruction pointer
  (ptrace), then names the symbol with `nm`.
- [stacks.py](stacks.py): inclusive time, from about 300 whole stacks that `gdb` read.

The shipped binary, `--machine`, on core 5, load 4 to 6. It isn't `perf`: there is no kernel time, and a share is good
to about a point (self) or six (inclusive).

### Where the time goes

**Most of it is finding out that `+` and `<` aren't the names of types.** Each read of a Base function's name goes
`read → read_global → base_name`, which asks `type_value(name)` before `builtins::op_of(name)`. `type_value` calls
`types::type_of::named`, which walks all 36 builtin types and **builds each one's `Decl`** (a `Vec` of its name,
pushed byte by byte, and a `Vec` of its parameters) to compare the name, then finds nothing. One turn of the loop has
three such reads.

| Inclusive share | plain loop | `fib(27)` |
|---|---|---|
| `eval_ir::move_one` | 92% | 93% |
| `eval_ir::read` | 80% | 68% |
| `eval::base_name` | 77% | 65% |
| `types::type_of::type_value`, `named` | **75%** | **64%** |
| `types::builtin` | 60% | 51% |
| `eval_ir::s_call` | 5% | 19% |

`move_one` is below 100% mostly because some stacks stop short of it. The recursion reads operands with the same
function, so it should pay the same (from reading; it wasn't profiled), and this doesn't move the ratios above.
Nothing was changed.

### Self time, top 20: plain loop

29101 samples, 63.3 s, every 2 ms.

| Self % | Samples | Symbol |
|---|---|---|
| 30.7 | 8946 | `types::builtin` |
| 12.3 | 3575 | `types::type_of::named` |
| 7.4 | 2156 | `heap::alloc::impl-Allocator-for-Heap::allocate` |
| 5.4 | 1564 | `types::param_slot` |
| 5.3 | 1542 | `alloc::vec::impl-Vec-T-A-2::truncate` |
| 4.7 | 1360 | `alloc::vec::shifting::impl-Vec-T-A::move_tail_to` |
| 3.4 | 986 | `heap::alloc::impl-Allocator-for-Heap::deallocate` |
| 3.2 | 929 | `eval::eval_ir::s_step` |
| 2.5 | 740 | `eval::builtins::op_of` |
| 2.4 | 690 | `eval::eval_ir::move_one` |
| 1.9 | 541 | `alloc::vec::buffer::resize` |
| 1.6 | 462 | `alloc::vec::impl-Drop-for-Vec-T-A::drop` |
| 1.5 | 424 | `heap::alloc::impl-Heaps::reallocate` |
| 1.4 | 415 | `eval::eval_ir::read` |
| 1.2 | 353 | `lexer::scan::same` |
| 1.2 | 346 | `alloc::vec::buffer::resize_or_abort` |
| 1.0 | 281 | `rattle_copy` |
| 0.8 | 231 | `base::values::Value::impl-Drop::drop` |
| 0.7 | 211 | `eval::builtins::apply` |
| 0.7 | 211 | `alloc::vec::editing::with_clones` |
the other 32 symbols: 10.8%

### Self time, top 20: `fib(27)`

1845 samples, 4.1 s, every 2 ms.

| Self % | Samples | Symbol |
|---|---|---|
| 28.3 | 522 | `types::builtin` |
| 9.8 | 180 | `types::type_of::named` |
| 7.1 | 131 | `heap::alloc::impl-Allocator-for-Heap::allocate` |
| 5.3 | 98 | `alloc::vec::impl-Vec-T-A-2::truncate` |
| 4.0 | 73 | `alloc::vec::shifting::impl-Vec-T-A::move_tail_to` |
| 3.8 | 70 | `heap::alloc::impl-Allocator-for-Heap::deallocate` |
| 3.7 | 69 | `types::param_slot` |
| 3.0 | 55 | `eval::eval_ir::move_one` |
| 2.8 | 51 | `eval::builtins::op_of` |
| 2.7 | 50 | `types::find` |
| 2.2 | 40 | `eval::eval_ir::s_step` |
| 2.0 | 36 | `alloc::vec::buffer::resize` |
| 1.7 | 31 | `lexer::scan::same` |
| 1.5 | 28 | `alloc::vec::editing::with_clones` |
| 1.5 | 28 | `alloc::vec::impl-Drop-for-Vec-T-A::drop` |
| 1.5 | 27 | `alloc::vec::buffer::resize_or_abort` |
| 1.2 | 22 | `heap::alloc::impl-Heaps::reallocate` |
| 1.1 | 20 | `eval::eval_ir::s_user_call` |
| 1.1 | 20 | `rattle_copy` |
| 1.1 | 20 | `eval::eval_ir::read` |
the other 45 symbols: 14.9%

Full lists: [results/samples-loop.txt](results/samples-loop.txt), [results/samples-fib.txt](results/samples-fib.txt).

### Moves per second

An iteration of the loop is **15 moves**, and a turn of `main`'s loop 16, counted by fuel: a move spends one unit
(`move_one`), an activation has 10^6, and `sum_to(66665)` finishes where `sum_to(66666)` runs out
([moves.py](moves.py); the recursion gives the same). So `loop.jl` is 500 × (20,000 × 15 + 16) = **150,008,000 moves**.

MOVES-PENDING

## Julia 1.14.0-rc1, as a yardstick (rough)

JULIA-PENDING

## What differs from the brief

- **`perf`** is refused, as above.
- **"Each activation has 10^6 moves"** isn't quite so: a callee starts with what its caller has left, and spends its
  own copy of that (`move_one`).
- **A string literal isn't supported** by Verne, so the first-byte program prints `:start`.
- **#1602's "the machine is about 10% slower on `fib(24)`"** didn't show: here it is 2% faster on `fib(27)`.

## Not run

Left for a quiet machine. Whether these branches build here wasn't tried.

**The collector's timings (A2),** in a clean worktree of `origin/spike/rfc02-together`. It builds B4's binary and that
branch's, which also has B2's proofs and handlers, and refuses a load of 4 or more unless `A2_ANY_LOAD` is set:

```sh
python3 docs/frontier/reviews/02/a2/timings.py          # 7 rounds of every program
```

**B1's `fib(27)`** (forecast: at most 1.03 on both evaluators), in a clean worktree of `origin/spike/rfc02-b1`:

```sh
git show spike/rfc02-a1:docs/frontier/reviews/02/a1/programs/fib.jl > /var/tmp/fib.jl
T=//crates/verne/cli/verne:verne_unproved; B=bazel-bin/crates/verne/cli/verne/verne_unproved
nice -n 19 bazel build $T && install -m755 $B /var/tmp/b1-with
git checkout b33144ae -- crates/verne/eval crates/verne/ir
nice -n 19 bazel build $T && install -m755 $B /var/tmp/b1-without
git checkout HEAD -- crates
for i in $(seq 15); do for b in without with; do for f in --machine --recursion; do
  /usr/bin/time -f "$b $f %U" taskset -c 31 /var/tmp/b1-$b $f /var/tmp/fib.jl > /dev/null
done; done; done
```

## How to run it

Build `//crates/verne/cli/verne` at `59866b01` and at `b33144ae`, and copy each binary out of `bazel-bin` (SHA-256 of
those timed here: `main` `b3e24301…`, streaming `9352b4ac…`). From the repository's root:

```sh
python3 docs/frontier/reviews/02/a1/timing.py run MAIN STREAM     # every batch, about 70 minutes
python3 docs/frontier/reviews/02/a1/timing.py julia JULIA
python3 docs/frontier/reviews/02/a1/timing.py table
```

[run.c](run.c) pins a program to a core and gives its user and system time and peak memory alone. Here: an AMD Ryzen
9 5950X under KVM, 32 vCPUs, the timed runs on vCPU 31, Rattle `3237c149`. The four first batches ran under the script
as first committed (`8ee63b54`), which had the load rule.
