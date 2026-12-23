# Quick fix 06: `base_name` looks up type names before builtins, about 71% of run time

*Issue draft, not filed. Checked 2026-12-23 against `4b500b9`; samples and timings from RFC 10's review at `7f00e9a`. Source: RFC 10, corrected by its review. Labels: `area:eval`, `enhancement`.*

## Problem

Every read of a name that isn't a Main global, `+` and `<` among them, goes through `read_global`
(`crates/verne/eval/src/eval_ir.rt:175`), which scans the globals and then calls `base_name`
(`crates/verne/eval/src/eval.rt:136`). `base_name` asks `type_value(n)` (`eval.rt:145`) before
`builtins::op_of(n)` (`eval.rt:148`). `type_value` reaches `named`
(`crates/verne/types/src/type_of.rt:142`), which loops over the 36 builtin type declarations (`COUNT`,
`crates/verne/types/src/builtins.rt:11`; 35 at `7f00e9a`), and `builtin(i)`
(`crates/verne/types/src/lib.rt:150`) allocates each one's name.

Sampled with `gdb`, `base_name` is about 71% of the shipped binary's inclusive time: 131 of 184 samples
on collatz (the perf report's 94, which gave 77%, and RFC 10's review's 90), and 73% of 44 on nested
loops. Binding `P = +; L = <; R = %; T = *` as Main globals, so that `read_global` finds them first,
took nested loops from 2.49 s to 0.67 s: about 4× from the lookup alone.

## Fix

Recognise builtins before type names, without building `Decl`s, and compute `op_of` once. The two
namespaces overlap: `op_of` gives `Float64`, `Int64` and `Bool` the operations 28–30
(`crates/verne/eval/src/builtins.rt:389-397`), and all three are type names, so a plain reorder would
read them as functions. Test `fn_op(op_of(n))` first (`builtins.rt:187`, which leaves out 28–30 and 35),
with the lemma that no name with `fn_op` has a `type_value`. The spec's `base_name` keeps its meaning.
RFC 10's review measured an unproved version: nested loops from 2.49 s to 0.72 s (3.5×) at the dev
level, and to 0.30 s (8.3×) with `o3` (quick fix 07).

## Done when

The nested benchmark (`docs/frontier/research/probes/perf/nested.jl`) runs at least 3× faster, with
`base_name`'s contract unchanged, and `Int64`, `Float64` and `Bool` still read as types.
