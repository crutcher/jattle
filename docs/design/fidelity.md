# Fidelity: what "the same as Julia" means

The decision is [ADR 0008](../../adr/0008-fidelity-contract/README.md), from RFC 08 (#923), adopted by
the maintainer on 2026-12-25. This page is the contract it adopts: the reference profile, the classes
of observables, the claim Verne makes, the rules for numerics, version as data, and the conformance
profiles and structural tests the maintainer asked for. The RFC's evidence and measurements are in
its draft PRs, #929 and #1499 (`docs/frontier/rfcs/08-fidelity-charter.md` and
`docs/frontier/reviews/08/` on their branches); this page cites them as "the RFC".

**In one paragraph.** Julia doesn't print one thing: the same 1.14.0-rc1 binary on one machine gives
three different float `sum`s, orders stdout and stderr differently on a file and on a pipe, fuses some
`muladd`s and not others, and prints `gensym` numbers that depend on everything the process did
before. So Verne's claim is a *refinement*: where Julia may choose, Verne makes one of Julia's choices.
The conformance tests check that choice against one fixed Julia (the **reference profile**: one
binary, one machine, one command line). Every observable has a **class** that says how it is compared.
Math is Julia's own source, copied with the reference build's choice at each `muladd` site. The Julia
version is data: a drift run, a ledger of differences, and a playbook for each bump.

## The reference profile

The reference is a binary on a machine, run with fixed flags, not a version number.

| Part | Value |
|---|---|
| Binary | The official Julia build for Linux x86-64, at the version in `tools/reference_julia` (1.14.0-rc1 until 1.14.0 is out, #366) |
| Word size | 64-bit. Verne is 64-bit Julia on every host |
| Machine | x86-64 with FMA (the reference machine is a Zen 3) |
| Threads | One |
| Command line | `julia -O1 --startup-file=no`, for every program the harness runs (`tools/reference_julia_flags`, read by every caller) |

**Why `-O1`.** At `-O1`, `sum`, `prod`, `mapreduce` and user `@simd` loops over floats run their leaves
in source order: the pairwise algorithm of `base/reduce.jl` as written. The default command line
vectorises them for the CPU it runs on, so its results change with the vector width (`…344` natively,
`…346` under `-C x86-64`, for one `sum`). In the RFC, `-O1` changed no expectation of the conformance
corpus and printed the default's element type on all 352 of RFC 06's cases. `--compile=min`, the
draft's flag, changed one program and one element type, and is not used.

**The proviso.** `-O1` is in order only while the system image holds no compiled float `+` or `*`
reduction. The harness checks that with a probe, `tools/julia/reduction_proviso.jl`: `regenerate.sh` runs it
before it writes an expectation, and the bump playbook reruns it. It also checks that `sum`, `prod`,
`mapreduce` and a user's `@simd` loop equal an in-order copy of `base/reduce.jl` on data where the orders
differ; under the default `-O2` those checks fail.

**Portability checks** run `-C x86-64` (a machine without FMA). Their differences from the reference
are a known list, not failures.

**Output order.** Verne writes stdout and stderr as the program runs, as Julia does on a pipe or a pty.
On a file, Julia buffers stdout to the end of the run; that is a stated difference, not copied. (#957
fixes Verne's order today.)

**Not RFC 12's profiles.** RFC 12 (#1248) names *limit* profiles (`cli`, `tests`, `difftest`): Verne's
own resource bounds, per target. A *conformance* profile here is a Julia binary and its command line.
The two are unrelated.

## Conformance profiles

The reference profile is one of several the harness can name (the maintainer, on #923). A profile is
data:
- a name;
- the binary: its version, the commit it was built from, and an archived copy or a release URL;
- the platform: architecture and CPU features;
- the command line;
- the table of the system image's module build ids (the type-hash rule below reads it).

| Profile | Status |
|---|---|
| **rc1**, the official 1.14.0-rc1 at `-O1` on x86-64 with FMA | The reference. Every expectation is written for it |
| **patched**, a build of 1.14 with Verne's upstream fixes (the Julia fork's `verne/1.14-patches`) | Room is made now; a profile once one patched binary is archived with its id table |
| **arm64** | Nameable, not built. Later, as a second platform |

**The rule.** An expectation belongs to the reference profile unless it says otherwise. A program whose
output differs on another profile keeps the reference's expectation and adds one for that profile,
named for it (for example `X.out` and `X.out@patched`). The harness takes the profile as an argument,
reads the reference by default, and compares each program with the expectation for that profile if
there is one, and with the reference's if not. So an extra profile costs files only where it differs.

The reference stays the official binary. A patched build is never the reference by default: its
expectations sit beside the reference's, and the maintainer decides if that ever changes.

## The classes of observables

Every observable is in one class, and the class says how it is compared.

| Class | Meaning | Examples |
|---|---|---|
| **Exact** | Byte for byte, for the pinned version | Integer arithmetic; `show` of values; `hash` of numbers, strings, symbols and tuples of them (so `Dict` order with such keys); seeded `Xoshiro`; closure names; element types (RFC 06) |
| **Profile** | Exact, given the profile's binary, machine and command line | Math functions; `x^n`; `muladd`; `sum`, `prod`, `mapreduce` over floats; type hashes (the rule below) |
| **Relation** | Equal up to a named normalisation | World numbers (#956); `gensym` numbers; addresses; file paths; user stack frames |
| **Any** | Julia may print many things. Verne prints one of them, and nothing is compared | Unseeded `rand`; `objectid` of mutables; `Dict` order with mutable keys, or with types declared in a module made at run time; the NaN payload of an `fma` of several NaNs |
| **Refused** | SPEC's "not supported" | `versioninfo`, `@time`, pointers, `Sys.CPU_THREADS` |

**Any** is what the refinement claim allows and the harness can't check: such output is not in the
corpus, unless a structural test (below) compares what it can. **Refused** is SPEC's mechanism
(`tests/conformance/unsupported/`); for what Verne will never print as Julia does, its message needs a
second wording without "yet".

## The claim: refinement

Where Julia may choose, the spec makes one choice, and Verne's behaviour is one of Julia's. That is
CompCert's shape (refinement against a non-deterministic source semantics), and SibylFS's use of a
spec as an oracle that decides whether an observed trace is allowed.

- `objectid` of mutables, and the build id of each module made at run time, are parameters that
  proofs about programs quantify over.
- Where Julia's choice is made by a flag, the profile fixes it.
- Where it is made by the optimiser, as with `muladd`, refinement allows any choice, but the harness
  can only compare with the binary. So the spec copies the binary's choice (the fusion map, below).

## Comparing output

**Per-program headers.** Each conformance program says how its output is compared, in a header
comment, in place of the ad hoc `sed` in `tests/conformance/regenerate.sh` and
`tools/shell/compare_julia.sh`:

```julia
# compare: exact | worlds | gensyms | addresses | paths | frames | merged | float | structure
```

`exact` is the default. Each other mode is one named normalisation of the Relation class, applied to
both sides. The harness runs Julia with the profile's command line.

As built (#1535): the header is a comment before the program's first line of code, and lists its modes
(`# compare: paths frames`). It names all of them, so it replaces the folder's default, which
`tests/conformance/compare_defaults.txt` gives where one rule covers a whole folder (`run/`: `paths
merged`; `syntax_errors/`: `paths`; `reports/`: `paths frames`). One library,
`tools/typescript/src/compare.ts`, reads the headers and applies the modes for `regenerate.sh`,
`tools/shell/compare_julia.sh` and `tools/python/binary_check.py`, and says exactly what each does.
`merged` is the merged-stream mode: stdout and stderr through one pipe, in the order they happen (#957),
up to Julia's first `ERROR: `, recorded as `.merged` where that holds more than stdout alone.
`structure` is #1537's, and refused until it is built.

**Float and exact tests** (the maintainer, on #923, 2026-12-24; #1634). Julia doesn't give one answer
for some float intrinsics even on the reference profile: run at top level, or called as a value, an
intrinsic goes through Julia's interpreter, which calls C, and compiled code, which Verne's specs
follow, differs (#1539, #1595). So each conformance program is in one of two classes:
- **exact**, the default: integers, logic and text, compared byte for byte (after its other modes);
- **float**: a program that prints a float that **arithmetic produced** (`+ - * /`, `sqrt`, an
  accumulation, a library function's result), named by the mode `float` in its header
  (`# compare: paths merged float`). Its output is compared by the **float relation**:
  - each float that `show` writes (`2.5`, `1.0e-5`, `1.5f0`, `Inf`, `NaN32`) is read as a float of its
    type, Float64 or Float32 (a Float16 prints as `Float16(2.5)`, and its number is read as a Float64,
    which is stricter);
  - two finite floats of one type agree when their bit patterns, as unsigned integers, differ by at
    most **4**: at most 4 ULPs apart;
  - any NaN agrees with any NaN of its type, and with nothing else; `Inf` agrees only with `Inf`;
  - all other text, a float's sign, integers, and the number of floats are compared byte for byte, so
    `-0.0` against `0.0` and `NaN` against `0.0` differ.

**Float only if computed** (the maintainer, 2026-12-24, on #1634). A program is `float` only if a
float it prints comes from arithmetic. One that prints only float literals (`2.5`, `NaN`) or exact
conversions (`Float64(3)`, `convert(Float64, 9007199254740993)` printing `9.007199254740992e15`,
`float(p)` in an error message) stays `exact`, byte for byte: those are the Exact class, `show`'s and the
conversion's bits, and a printing or rounding bug there must not hide inside the tolerance. So `float`
is never a folder's default; it is written per program, on the programs whose floats are computed.

**Why ULPs, not a relative bound.** Julia's `show` writes the shortest decimal that reads back as the
float, so the text names the float exactly, and the distance between two of them is an integer: the
same in each implementation of the relation (`tools/typescript/src/compare.ts`, and
`tests/conformance/run_check` in Rattle), with no float arithmetic and no epsilon to choose near zero or
among subnormals. What the relation is for, a `muladd` fused or not, or a reduction in another order,
moves a result by a few roundings; a wrong algorithm or constant moves it by far more. 4 leaves room
for a few roundings in a chain.

**What no tolerance absorbs** is a **known profile difference**, listed with its reason in
`tests/conformance/profile_differences.txt`: per program, a whole line of Julia's against Verne's. The
entries on record, probed on the reference profile:

| Expression, at top level | Julia (interpreter) | Compiled, which Verne follows |
|---|---|---|
| `Core.Intrinsics.fptosi(Int64, 1e300)` | `0` | `-9223372036854775808` |
| `reinterpret(UInt64, ceil_llvm(x))`, `x` a signalling NaN | `0x7ff4000000000000` | `0x7ffc000000000000` (quieted) |
| `reinterpret(UInt64, fma_float(1.0, 1.0, x))`, the same `x` | `0x7ff4000000000000` | `0x7ffc000000000000` |
| `muladd_float(0.1, 10.0, -1.0)` | `0.0` (unfused) | `5.551115123125783e-17` (fused) |

NaN payloads are bits, printed as integers, so the float relation doesn't reach them; and a `muladd`
whose result cancels is not a few roundings off. An unfused `muladd` that doesn't cancel is within the
tolerance, and needs no entry.

This is a relation of the conformance harness, not a profile axis: the reference profile is still the
one above, and Julia's interpreter isn't a profile. Where a float's bits are stated, they stay Exact or
Profile: the crates' difftests against compiled Julia and the intrinsics' specs (#1539) are bit-exact.
The `float` relation is a named relation, written in the program's header, so no tolerance is implied
anywhere else.

**Stack traces** are compared on the error line, `in expression starting at`, and the *user* frames:
name, signature, `file:line:column`. Base frames, `[inlined]` markers and `repeated N times` counts are
normalised away. Verne can't match Base's frames with its own prelude.

**Structural result tests** (the maintainer, on #923). Some tests compare the *value* a program
computes, not the bytes it prints:
- results whose printed order is in **Any**, such as a `Dict` keyed by mutable objects or by types of
  a module made at run time: compared as a set of pairs;
- results whose printing differs across versions or profiles while the value doesn't;
- results of the same program on two profiles.

The printed result is read back into a tree (Julia's `show` output is Julia syntax for the values the
corpus uses), unordered containers are put in a canonical order, floats are compared by their bits, and
the trees are compared. A test opts in with `# compare: structure`. Tolerances are never implied: a
float compared within a tolerance is a named relation, written out.

## Names that depend on history

- **Closures and lowering's own names** come from a per-module counter, as rc1's JuliaLowering derives
  them: two numbers per top-level closure (`#1` prints; its type is `#1#2`), shared with keyword-body
  names; the first free `h##i` binding for a closure inside a function `h` (`#h##0`). A global counter
  would diverge. This is decided before closures land in M7.
- **`gensym()`** uses one counter for the whole process in Julia, so its numbers are compared up to
  renaming (`# compare: gensyms`, M12).

## Numerics: Julia's source over specified intrinsics

**A small intrinsic set,** each with an AnTT spec on bits, in the builtins table:
- `add`, `sub`, `mul`, `div`, `sqrt`, `rem`;
- `fma` (RattleIeee's `mul_add`, with Julia's NaN propagation layered on top), and `have_fma` true;
- `neg`, `abs`, `copysign`, `ceil`, `floor`, `trunc`, `rint`;
- conversions (`fptosi` and `fptrunc` among them), `reinterpret`, and the NaN rules, with `fma`'s
  stated on their own.

Never read NaN bits or a `mul_add` result from a host float: build them, as
`crates/verne/base/specs/Float64.antt` already builds its NaNs.

**`muladd` is not one intrinsic: the per-site fusion map.** Julia leaves each `muladd` to LLVM, call
site by call site. In copied code, each `muladd` site is written out as `fma` or as a rounded `*` then
`+`, as the reference binary compiles that site. A fusion map records the choice for each site, with
its evidence: the mismatches against the reference over a bit sweep, with that site flipped. A site
whose flip moves no sampled result is marked "either". The map is regenerated at each bump, since a new
LLVM or a new caller can flip a site.
- `exp`: all seven sites fused, which gives rc1's bits on 10^6 inputs.
- `x^n` (`pow_body`): every site fused but the final `muladd(x, y, err)` (`base/special/pow.jl:151`),
  which rc1 leaves unfused because the other arm of its `ifelse` computes `x*y`. Verne copies rc1
  (the maintainer, on #923): fusing it would differ on 128,078 of 10^6 results.

**Math functions are Julia code,** copied from the pinned `base/special/*.jl` with provenance (file,
lines, tag) and the fusion map, and tested by bit sweeps against the reference. No correctness proof
about `exp` is needed to claim fidelity; only the intrinsics need specs, and a version bump becomes a
source diff and a rerun of the map. Until the prelude can express them, a few may be builtins marked
temporary, transcribed from Julia's code, never from Rattle's own elementary functions.

**`BigFloat`** is correctly rounded, as MPFR is ([numbers.md](numbers.md)). `Float64` math is not:
it is whatever Julia's code computes, and "correctly rounded" is never carried over to it.

**`hash` spans the numeric tower.** `hash(1) == hash(1.0)`: integer-valued floats hash as integers,
and the rest through `decompose` (`base/hashing.jl`). `Int`, `Float64`, `BigInt`, `BigFloat` and
`Rational` agree.

**Type hashes, one rule.** `objectid` and `hash` of a type, of an immutable instance, and the order of a
`Dict` keyed by either, are computed by Julia's C recipe from the type's name, its parameters and its
module's build id.

| Where the type is declared | Class |
|---|---|
| A type name `jl_init_types` makes (`Int64`, `Bool`, `String`, `Symbol`, …): build id 0 | **Profile**, the same in every 1.14 build |
| A module of the reference's system image (80 of them declare a type) | **Profile**: the ids are a table of the profile |
| A module made at run time | **Any**: its id is a parameter |

So the type store keeps, per declaration, the name, the declaring module, and whether `jl_init_types`
made it. From 1.15 (JuliaLang/julia#65077) the seed is the module's hash, and the whole row becomes
**Exact**.

## Version as data

Verne tracks one Julia version at a time. No proof carries a version parameter.

1. **A drift run,** weekly and before any bump: every conformance program and the difftests, against
   the pinned release, the next release and the nightly. Its output is a list by expectation, not a
   rewrite. It also catches the harness's own tools breaking on a new JuliaSyntax.
2. **A ledger,** `docs/julia-versions.md`: one row per difference, with the program, the old and new
   output, the upstream change, the Verne files affected, and a class: intended, upstream bug, build,
   history, or harness.
3. **A greppable tag** (`julia>=1.14`) on each spec definition whose behaviour is specific to the
   version.
4. **Version-tagged expectations** only for cases known ahead of time (`X.out@1.15`), named as profile
   expectations are.
5. **The bump playbook:** regenerate the tables (the builtins table's, RFC 06's version rows); run
   drift; triage into the ledger; rerun the fusion map, the reduction proviso and the build-id table;
   change specs one branch per layer, bottom-up, as #366 did; flip `tools/reference_julia`; delete
   superseded tags.
6. **Editions:** Verne implements one syntax edition and refuses another.

## What follows

The issues that build this contract are listed on #923, each under the milestone it serves. The order
that matters: the harness's command line and headers before multi-profile expectations, structural
tests and stack-trace scoping; the intrinsics before the fusion map and the first transcribed math
function (#793); the type-hash rule before M9's `Dict` (#1239); closure naming before M7's closures.
