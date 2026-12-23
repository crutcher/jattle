# RFC 04's experiment: `r_type_decl` in `lower-refines`

*Run 2026-12-23 on `review/rfc-04`, cut from `scratch/frontier` (crates at `7f00e9a`). The code is
commit `a174896` ("spike: reval and lower-refines cover abstract type declarations"). Builds ran as
`nice -n 19 taskset -c 16-31 bazel ...`, on cores that other review sessions were using at the same
time, so the times have a few seconds of noise.*

## What was built

`Supp` no longer leaves out `sc.r_type_decl`, so `lower-refines` covers `abstract type t <: s end`.

| File | Added / removed | What |
|---|---|---|
| `lower/specs/Reval.antt` | +31 / −2 | `type_decl_r`: the supertype read as `eval_ir` reads `sup_operand` (`sup_r`), then `eval_ir`'s own `declare_type_v` run on the process (`on_process`, on a frameless machine `bare`). Nothing of `eval_ir`'s semantics is copied. |
| `lower/proofs/Refine.antt` | +81 / −3 | `sup-reads`, `decl-type-frame` (`declare_type_v` reads and changes only the process; `grind_qf`), `decl-type-ctl` (it goes on or fails; `grind_qf`), the node lemma `type-decl-node` (about 45 lines, modelled on `take-global-node`), the `Supp` and `pass-refines` lines. |
| `lower/proofs/RevalLen.antt` | +6 / −1 | `reval-len`'s case. |
| `lower/src/reval.rt` | +34 / 0 | The executable twin's arm (`type_decl_r`, `declare_on_process`). |
| `lower/proofs/Reval.antt` | +6 / −6 | The twin's positional proof, reshaped: the new arm, and the default arm's list one shorter, in two proofs. |
| `eval/src/eval_ir.rt` | +2 / −2 | `declare_type_v` and `core_name` made `pub`, for the twin. |
| **Total** | **+160 / −14** | 128 lines without comments or blank lines. |

## Measured

- **Lines:** 160 added, 14 removed (`git diff --numstat e319ce2 a174896`).
- **Check time:** `bazel build //crates/verne/lower` passes. "Checking the theorem of `lower`" took 132.1 s,
  against 129.8 s at the baseline, which is within the noise. The cold baseline build of `lower` and its
  dependencies took 7 min 58 s; the rebuild after the change took 2 min 39 s, because eval was rechecked
  for the visibility change.
- **Iterations:** two `.dev` runs (1 min 22 s, then 23 s). The first found only the twin's proof out of
  step. The new Refine lemmas, both `grind_qf` calls included, passed on the first try, so they were
  checked by planting bugs.
- **Planted bugs** (`plants.json`, run with `tools/python/plant.py`), each refused in `Refine.antt`:

  | Plant | Refused at |
  |---|---|
  | `ctl-false`: `decl-type-ctl` claims `≡ false` | `decl-type-ctl` (Refine.antt:3531) |
  | `node-steps`: the node's walk claims 2 steps | `type-decl-node` |
  | `frame-drops-process`: `decl-type-frame` claims the machine is unchanged | `decl-type-frame` |
  | `reval-value`: `on_process` gives `int 0` for `nothing` | `type-decl-node` (Refine.antt:3571), and the twin |
  | `lowering-wrong-supertype`: `sup_operand none` reads `Core.Int64`, a lowering bug | `sup-reads` (Refine.antt:3515), and `linearize.rt` |

  The last one is the point of coverage: a wrong supertype in `abstract type T end`'s lowering is now
  refused by the theorem. Before, `Supp`'s `⊥` let it through, and only a conformance program or a
  difftest would have caught it.

## What it does not show

`abstract type` makes `has_def` true (`lower/specs/Desugar.antt:424-428`), so `run_program` runs that
statement, and every later one, by `eval_ir_in` (`lower/specs/Run.antt:90-99`). `lower-refines` is
stated over `eval_ir`, the mode without method bodies. So this coverage reaches no statement that a
real run executes until a lemma bridges the two modes (RFC 04, Proposal 4a). What it measures is the
price of one declaration's node lemma, not coverage of real programs.

## How to rerun

```sh
git worktree add ../review-rfc-04 review/rfc-04
cd ../review-rfc-04
printf 'common --override_module=rattle=%s/rattle\n' "$(realpath ../rattle)" > user.bazelrc   # docs/TOOLCHAIN.md's Rattle checkout, beside this one
nice -n 19 taskset -c 16-31 bazel build //crates/verne/lower
python3 tools/python/plant.py docs/frontier/reviews/04/plants.json
nice -n 19 taskset -c 16-31 bazel shutdown
```
