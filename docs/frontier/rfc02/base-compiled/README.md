# Compiling Int64 methods from Base

The generator reads lowered Julia 1.14.0-rc1 methods and emits a total
Rattle library for x86-64 Linux. Pass Int64 bits as `u64`. In [the API](src/lib.rt),
`gcd`, `lcm`, `modulo`, `remainder`, `div`, `fld`, `cld` and `divrem` return a
`Result`. Error 1 means OverflowError and 2 means DivideError. The other
functions return words or booleans.

## Reproduce it

From the repository root, set `JULIA` to the rc1 binary. Only a fresh
export needs `EVAL_WORK`, an existing scratch directory. Omit `CHECK=1`
to regenerate the checked-in files.

```sh
b=docs/frontier/rfc02/base-compiled
nice -n 19 "$b/tools/export.sh"                 # optional fresh export
nice -n 19 env CHECK=1 bun "$b/tools/generate.ts"
nice -n 19 bazel build --jobs=2 "//$b:base_compiled" "//$b/bridge" \
    "//$b/bench:calls" "//$b/bench/edges:edges"
nice -n 19 "$JULIA" -O1 --startup-file=no --threads=1 \
    "$b/bench/edges/check.jl" "bazel-bin/$b/bench/edges/edges"
nice -n 19 bun "$b/bench/measure.ts"
```

The edge check compares words, both tuple fields and exception kinds.
The timing driver prints five samples and a warmup for each fixed success
case. Medians exclude warmup. They include loop overhead, barriers and
conversion to one word. The drivers sit outside the library's theorem.

## What the build checks

For each public Base method, the exported call reaches an ending exactly
when that ending equals the decoded result. [Run](specs/Run.antt) compares
two stopping times at their sum. This covers one thread taking quiet steps.
It assumes the export and native backend. Later method additions and
observable effects during a call are outside the claim.

The generator reproduces the existing bodies of `inner`, `gcd` and `lcm`.
It uses handwritten rules for these methods and for rounding. In particular,
`fld` needs sign masks and `cld` needs a conditional offset.

* [The loop rule](tools/binary.ts) recognizes one back edge. It tracks the
  odd operand and common power of two. The sum decreases. The private
  `_gcd` becomes `inner`, with a nested-call theorem for nonzero inputs with
  first different from typemin. Public `gcd` also covers the three overflows
  and identifies the lazy messages in the source heap. The code returns a tag.
* `lcm` calls `gcd` and checks the product of magnitudes once. Its
  [rule](tools/product.ts) uses the prior `BaseLcm.lcm_is` theorem and
  [arithmetic lemmas](specs/Products.antt). It covers the exception reference.
* For twelve more methods [the generator](tools/generate.ts) follows slots
  and SSA values. Samples collect methods and suggest step counts.
  The parity methods lower `rem(x, 2)` to `srem(x, 2)`. Its contract requires
  a nonzero divisor.
  Registrations supply result types and some branch points. Reduction
  checks the paths on symbolic inputs, including errors. New loops need
  invariants. The selection and rounding rules accept specific shapes.
* [The adapters](bridge/src/lib.rt) give five divisions the evaluator's
  Outcome contracts. A sixth relates `abs` to its magnitude helper.
  The evaluator itself does not depend on this crate.
