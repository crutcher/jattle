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

# What the theorem reaches, counted

*Run 2026-12-23 on `rfc/04`, in the follow-up without builds, on `tests/conformance/run` at `origin/main`
`1bde1a2` (98 programs; the same files as at `4b500b9`).*

`coverage.jl` parses each program with Julia's own parser, flattens it to top-level statements as
`lower/specs/Run.antt` does, and classes each statement by its syntax. `coverage.txt` is its output:

| Class | Statements | Reached by |
|---|---|---|
| `before` the first definition | 307 (45.8%) | `lower-refines`, today |
| `plain`: after it, defining nothing and calling nothing of the program's | 126 (18.8%) | the bridge (RFC 04, item 2) |
| `abstract` | 14 (2.1%) | items 1 and 2 |
| `fn_decl` | 1 (0.1%) | items 2 and 3 |
| `method`, structs included | 112 (16.7%) | item 8 |
| `calls` of the program's functions or types | 111 (16.5%) | item 8 |

It is approximate. It reads syntax, not what runs: a call through a global that holds a builtin counts as
`calls`, and statements after an uncaught exception are counted too. It doesn't check the theorem's size
bounds.

```sh
julia +1.14.0-rc1 --startup-file=no docs/frontier/reviews/04/coverage.jl tests/conformance/run
```

At `7f00e9a` it gives 70 programs, 25 of which define something. The review counted 24, with `grep`.
