# A separate image of Base

From `unknown-inputs`, run the first command for the verdict. The second
also exports the roots, regenerates the four path files and runs the rc1
comparison. Set `JULIA` to the rc1 executable if needed. `EVAL_WORK` is
a scratch directory. The script uses its `GcdImage.antt`.

```sh
nice -n 19 ./antt.sh check --no-cache -j 2 --process-memory 4GiB src
nice -n 19 base/regenerate.sh
```

**Read** `src/BaseImage.antt:1932–2040,3654,3755,5675,5989`. The numbers in
the theorems are type numbers of functions in this image. `gcd.jl` calls
the Base functions to collect the methods. The theorems start calls to the
functions themselves. The image contains the two follow-up trials too.
The exporter puts its local path in two comments. Regeneration shortens
just those paths.

**Proved** by the files below. Each row gives the dependency on a
generated file and the extra argument made by hand.

| Base method | Generated file | Proof to read |
|---|---|---|
| 117, `_gcd` | BaseInner | BaseLoop.round, loop, plain_is, inner and BaseNumbers |
| 113, `gcd` | BaseOuter | BaseGcd.gcd_is, program_is and BaseErrors |
| 195, `lcm` | BaseLcmPaths | BaseLcm.lcm_is, BaseProducts.least_multiple_is and BaseDivide |
| 209, `isqrt` | BaseSqrtPaths | BaseSqrt.positive and domain_error, both conditional, the closed examples and BaseCorrection |

The first two use number lemmas adapted from
`../../prove-base/antt/src/Gcd.antt`. BaseProducts and BaseCorrection use the
arithmetic from Lcm and IsqrtNum there. None imports the other machine.
BaseDivide discharges a conditional primitive using a proof of its guard.

## What to take back to the generator

**Read** `flatten.ts` here, a copy of `../flatten.ts` with the following
changes. After `./antt.sh check src`, run `nice -n 19 bun base/flatten.ts gcd`
or substitute `_gcd`, `lcm` or `isqrt`. Run one at a time. It uses the
output module for its queries. It checks what it emits.

* Select a method by file and line. The first definition of a generic
  function can have no body. For the loop, look through `every` in the
  signature and retain T = Int64 for the final `% T`. See BaseLocal.
* BaseScan follows straight stretches in AnTT and tracks depth relative
  to the caller. It returns the move number and the needed data only.
  `ask` requests whole normal forms. `matches` recognizes the checker's
  own expansions of word operations including the 64 low-zero tests.
  Replaying by reduction checks each abbreviation and step count.
* `tree` joins paths with BaseCommon.together. This uses the log
  concatenation lemma. Comparing the full runs directly reached the
  checker limit on the two loop exits.
* `routes` uses BaseCalls.through at a selected binary call. It resumes
  with a fresh word. Its theorem requires the callee proof at that word.
  A `Site` supports both main and an arbitrary caller. Selected statement
  boundaries leave continuations for the division and Float64 trials.
* At allocation the symbolic search stops. `throws` checks the three
  specified input pairs as complete programs. The counts come from
  `lasts`, then the proof checks the exception and the actual heap.
  The exhaustive case split is in BaseGcd. No theorem relies on a claim
  that the search found every path.

These choices are specialized to this export. They do not implement a
general symbolic heap, exception handler or floating-point solver.

## Counting the work

**Ran** these commands from `unknown-inputs`. Each group in the first
four lines gives the hand files for one row of the table. The fifth
counts the shared modules. The registration lines in `Lib.antt` are
excluded. Hand counts include imports, comments, blanks and reuse.

```sh
wc -l src/Base{Loop,Numbers}.antt
wc -l src/Base{Gcd,Errors}.antt
wc -l src/Base{Lcm,Products,Divide}.antt
wc -l src/Base{Sqrt,Correction}.antt
wc -l src/Base{Common,Local,Flat,Scan,Calls}.antt
wc -l src/Base{Inner,Outer,LcmPaths,SqrtPaths,Image}.antt
wc -l base/{flatten.ts,regenerate.sh,gcd.jl,check.jl}
git diff --no-index --numstat flatten.ts base/flatten.ts
```

**Read** the source of the comparison in `check.jl:4–45`. It widens each
word to Int128 before taking magnitudes. Repeated remainder gives the
expected gcd. Success requires the exact Int64 result. Overflow requires
the error type and the unrendered fields. All ordered pairs of 50 edge
values plus 3,750 seeded pairs in both orders give 10,000 pairs. The
check asserts uniqueness and exactly three throws. It runs rc1 against
this specification independently of AnTT.
