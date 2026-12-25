# Quick fix 14: dispatch rescans the whole type store for every method-table entry

*Issue draft, not filed. Checked 2026-12-23 against `b7dd902` (`main` after #825); the cited files are
unchanged at `4b500b9`. First measured against `7f00e9a` in RFC 10's review, whose files
(`docs/frontier/reviews/10/`) are on branch `review/rfc-10`. Source: RFC 10's review. Labels:
`area:types`, `area:eval`, `enhancement` (there is no `area:dispatch` label).*

## Problem

A call's cost grows with the number of methods defined times the size of the type store, so a program
that defines many functions gets slower on every call, quadratically in its own size:

```bash
{ for i in $(seq 0 1999); do echo "k$i(x) = x"; done
  printf 'h(x) = 1\nfunction f(n)\n s=0\n i=0\n while i<n\n  i+=1\n  s+=h(i)\n end\n s\nend\nprintln(f(20000))\n'
} > fns_2000.jl
```

Julia 1.14.0-rc1 prints `20000` in 0.3 s. `verne`, built from `b7dd902` (proved, dev level), prints it
after 132 s; the same program without the `k` functions takes 0.10 s. Defining the 2,000 functions takes
under 0.1 s; the time is in the 20,000 calls of `h`.

## Evidence (file:line at `b7dd902`, the same at `4b500b9`)

- Every call dispatches over the one shared method table: `dispatch` (`crates/verne/dispatch/src/lib.rt:142`)
  calls `applicables` (`:85`), which asks `applicable` (`:60`), and so `sub` (`:40`) and
  `is_subtype_fast` (`crates/verne/types/src/fast.rt:190`), once per entry. `wins` (`lib.rt:101`),
  `first_winner` (`lib.rt:123`) and the ambiguity check's `beats` (`crates/verne/eval/src/ambiguity.rt:26`)
  ask it again for the applicable entries.
- `fast_sub` decides tuples by structure, but at a leaf that isn't structural (a function's type, a
  nominal type) it calls `is_subtype` (`fast.rt:184`; also `:130`, `:155`, `:165`).
- `is_subtype` starts with `let bd = bound(store)` (`crates/verne/types/src/subtype.rt:456`), and
  `bound` (`subtype.rt:434`) reads every node of the store to find the widest tuple.

So a call costs (entries in the table) × (nodes in the store), and both grow with each definition:
each method adds an entry and at least two nodes. The gdb sampler put 97% of a 1,000-function version of
the program in `subtype::bound` (RFC 10's review, `docs/frontier/reviews/10/samples/s_fc.agg.txt`). The
same rescan is half the time of a slice-A-shaped load (RFC 07's generator, 6,591 methods): its 20 calls
at the end took 0.58 s of 1.42 s.

## Fix

Compute the bound once per dispatch and pass it down. The store doesn't change while `dispatch` runs (it
borrows it shared), so the value stays `sa.bound store`:

- `subtype.rt`: `is_subtype_bd(store, ds, a, b, bd)` with `requires { bd ≡ sa.bound store.now }` and
  `is_subtype`'s contract; `is_subtype` calls it with `bound(store)`.
- `fast.rt`: `fast_sub`, `tup`, `var`, `all2`, `all_then` and `any_member` take `bd` with the same
  `requires`, and call `is_subtype_bd`; `is_subtype_fast` keeps its contract and computes `bound` once;
  a new `is_subtype_fast_bd` takes it.
- `dispatch/src/lib.rt`: `dispatch` computes `bound(store)` once and passes it to `applicables`,
  `wins`, `first_winner`, `applicable`, `beats` and `sub`; `ambiguity.rt:26` passes `bound(store)`.

No spec changes; each contract gains one `requires`, whose proof at each call is the call's argument. An
unproved version is RFC 10's review spike `37d4d7e` on `review/rfc-10`; it applies to `b7dd902` and to
`4b500b9` without conflicts (the four files it changes are the same in both). A later step is to keep the
bound in `Defs` beside the store (it only grows, as the store does), which removes the scan altogether;
that changes `pr.Defs`, so it belongs with RFC 10's stage 1.

## Measured (unproved spike, not the fix itself)

Against `b7dd902`, built from a clean export, CPU seconds (user + sys), load average 5–11
(`docs/frontier/reviews/10/results/timing_main.txt`):

| Build of `b7dd902` | Without the `k` functions | `fns_2000.jl` |
|---|---|---|
| Shipped: `:verne`, proved, dev level | 0.10 s | 131.9 s (one run) |
| With `37d4d7e` applied: `:verne_unproved`, dev level | 0.10 s | 2.28 s (2.27–2.29, three runs) |
| The same with `o3 = True` | 0.05 s | 1.32 s (1.28–1.32) |

The hoist alone, at the same build level, is 58× on this program.

The many-functions sweep (RFC 10's review, at `7f00e9a`; `docs/frontier/reviews/10/sweep.sh`): K
one-method functions, then calls of one defined after them; per-call cost from medians of 3 runs.

| Functions defined | 125 | 250 | 500 | 1,000 | 2,000 |
|---|---|---|---|---|---|
| Shipped | 40 µs | 135 µs | 445 µs | 1.74 ms | 6.56 ms |
| O3, builtins first (quick fixes 06, 07), no hoist | 20 µs | 70 µs | 258 µs | 973 µs | 3.74 ms |
| The same with the hoist | 4.5 µs | 8.0 µs | 15 µs | 29 µs | 61 µs |

Without the hoist a call grows as K² (about 1.6 ns × K² shipped: about 1.2 s per call at Base's 27,500
methods); with it, linearly (30 ns per function). The linear term left is the walk of the shared table,
which per-function tables (RFC 10's stage 1) would remove.

All 89 programs of `tests/conformance/run` at `b7dd902` print the same under the spike as under the
shipped binary (70 of 70 at `7f00e9a`).

## Done when

`fns_2000.jl` runs at least 30× faster at the shipped build level (the spike: 132 s → 2.3 s), with
`is_subtype` and `dispatch`'s contracts unchanged apart from the added `requires`, and a conformance
program with many definitions and a hot call guards it.
