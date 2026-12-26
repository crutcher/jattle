# Int64 fast paths against Julia 1.14.0-rc1

**Proved** for every pair of Int64 inputs to each binary function below.
The unary calls cover every Int64 input at the six indicated exponents
and for decimal `string`. The one **difference** found is a coverage gap
at another negative exponent.

| Function | Proved statement · function type ID / moves | Hand | Script |
|---|---|---:|---:|
| `mod` | `Division.modulo` 113 / 62 | 106 | 7 |
| `rem` | `Division.remainder` 114 / 4 | 26 | 7 |
| `div` | `Division.div` 176 / 4 | 44 | 7 |
| `fld` | `Division.fld` 179 / 579 | 95 | 7 |
| `cld` | `Division.cld` 189 / 235 | 98 | 7 |
| `<=` | `Le.le` 135 / 4 | 20 | 0 |
| `!=` | `Ne.ne` 119 / 12 | 19 | 0 |
| `<<` | `Shifts.shl` 161 / 228 | 0 | 15 |
| `>>` | `Shifts.sshr` 156 / 228 | 0 | 15 |
| `>>>` | `Shifts.ushr` 201 / 228 | 0 | 15 |
| `x^0, x^1, x^2, x^3` | `Powers` 219 / 22, 221 / 11, 210 / 15, 223 / 31 | 65 | 0 |
| `x^-1, x^-2` | `Inverse` 226 / 52, 231 / 57 | 74 | 0 |
| `string(x)` | `String.string` 114 / some finite n | 423 | 1269 |
| Shared | Setup, guards, rounding, counts, headers | 340 | 28 |

## What agrees

**Proved** in [Common](src/Common.antt), [Named](src/Named.antt) and the
modules in the table. In particular the two statements for `mod` are

```antt
Division.modulo : Pair 113 62 (named_op "mod")
Modulo.modulo   : Pair 113 62 h.modulo
```

Here `h` is the imported `Rattle.base.specs.Int64`. Expand
`Pair f n (named_op name)` as follows.

* For any host and any natural numbers x and y below 2^64, boot the
  exported function object of type f on the two Int64 bit patterns.
* Drive thread zero for n moves with the definition's `ours` choices.
  The budget need not be minimal. The conversation must stay empty.
* `Agrees` compares that result to
  `Builtins.call_full (bytes name) [ int x, int y ]`. Require a finished
  return with the right tag and bits (Bool uses 0 or 1, Float64 uses
  `to_bits`), or the uncaught fieldless `DivideError` for `divide_error`.
  For a string require a returned String reference and a successful
  `read_text` of exactly the specified bytes in that final state.
  No other outcome qualifies.

**Proved** [Modulo](src/Modulo.antt). Dividing by zero raises
`DivideError`. Otherwise Base adds the divisor to the signed remainder
exactly when that remainder is nonzero and the signs differ. The proof
turns the high bit of their XOR into this sign test. It covers even
`mod(typemin(Int64), -1) == 0`. [Divide](src/Divide.antt) and
[Guard](src/Guard.antt) account for the overflow exception in div, fld
and cld on that same pair.

**Proved** [Powers](src/Powers.antt), [Inverse](src/Inverse.antt) and
[String](src/String.antt) use this same relation with one argument.
`Literal` starts at a Julia wrapper for each exponent. `String.string`
starts at Base.string with default arguments and supplies a finite move
count for each input. It uses DigitsImage. All other IDs use MethodsImage.

**Read** `crates/verne/eval/specs/Builtins.antt:1949–1950`,
`crates/verne/ast/specs/Lib.antt:177–188`,
`crates/verne/lower/specs/Desugar.antt:1327–1338` and rc1
`base/intfuncs.jl:470–492`. The names used here include Verne's builtin
lookup. For nonnegative literals Verne calls `^`. For negatives it calls
`literal_pow` with the function and two integers. Julia lowers the wrappers
to `literal_pow` with a `Val`. These six are the specialized cases for Int64.
There is no equivalence claim for a variable exponent or other literals.

## A difference

**Ran** the three lines of [unsupported.jl](unsupported.jl) with rc1.

```julia
x = 2
y = x^-3
println(y)
```

```sh
nice -n 19 "$HOME/.local/opt/julia-1.14.0-rc1/bin/julia" -O1 --startup-file=no --threads=1 -C x86-64 unsupported.jl
```

It printed `0.125`. **Proved** `Powers.minus_three` yields Verne's
`thrown unsupported`. `Powers.unsupported_negative` gives that outcome
for every Int64 base and every negative Int64 literal below −2.
**Read** `crates/verne/eval/specs/Builtins.antt:1685–1706` and rc1
`base/intfuncs.jl:483–492`. Julia uses Float64 raised to an integer here.
Verne explicitly leaves this case out. It gives no numeric answer.

## Reproduce from an empty work folder

**Ran** here with the desk tools. Use an absolute `EVAL_WORK` directory
outside the checkout. The shell scripts default to the desk versions of
rc1, AnTT and the sibling Rattle checkout. Set `JULIA`, `ANTT` or
`RATTLE` to override them. If you have older exports, run `./image.sh`
again before checking. The old files contain checkout paths.

```sh
nice -n 19 ./image.sh
nice -n 19 bun generate.ts
nice -n 19 bun writer.ts
nice -n 19 ./check.sh --no-cache src
wc -l src/*.antt *.ts
```

**Ran** these commands in the original checkout and a copy under a
different path. Both exports matched [image.sha256](image.sha256) in
both locations. Regeneration left the proofs unchanged. AnTT accepted
2,798 declarations in 29 modules, zero with holes, and elaborated all
400 dependency modules.

**Read** [image.sh](image.sh#L4), `../definition/tools/export.jl:1229–1287`
and [check.sh](check.sh#L7). Sample calls collect methods. The proofs
use the images, never the lists of expected sample answers. In each
image Julia includes the checkout path in two comments about `detours`.
`image.sh` makes just these paths relative, keeping the file and line.
`check.sh` verifies the full files before building a fresh AnTT project.

**Read** [mount.ts](mount.ts#L25) and [types.ts](types.ts#L7). The project
links the original definition and spec files, including Base, Int64,
Print, Ops and Builtins. The standalone namespace imports only the needed
children of core, std and eval. The script reconstructs the required
Rattle types, constants and tables from source. The export, that
reconstruction and AnTT's native extensions are trusted. The theorems
cover booted calls in the pinned images. They do not verify the exporter,
an arbitrary caller's state, compilation or the shipped binary.

## What can be generated

**Read** `../unknown-inputs/flatten.ts:1–5,184–193`. It already follows
both sides of a test. It stops at throws on unknown values and
reads of unknown objects. The first three calls show what to add.

1. **Read** [methods.jl](methods.jl#L22) and rc1 `base/div.jl:470–495`.
   Export exceptional paths too. For example, fld and cld need an actual
   constructor call (`MethodsImage.antt:6086`). Find the function ID
   in the export. Reduce from boot until an unknown blocks the next move.
2. **Proved** [Remainder](src/Remainder.antt), [Divide](src/Divide.antt)
   and [Modulo](src/Modulo.antt). Split the effect of a checked primitive
   into a throw and a returned value. For `ifelse`, split the condition
   inside the value. `Common.cut` resumes at that instruction. AnTT
   checks the step by reduction. Lift each equality through the remaining
   drive with `ap` and check both endings. This leaves the arithmetic
   guard and result to prove.
3. **Ran** [generate.ts](generate.ts#L15). It reads IDs, emits the five
   links to the named calls and writes all three shift proofs from
   recipes and sample step counts. It does not discover where to split.
   **Proved** [Counts](src/Counts.antt) handles negative counts through
   −2^63 and magnitudes ≥64. [Rounding](src/Rounding.antt) shares one
   fact between fld and cld. For positive a and b, one plus (a−1) ÷ b
   equals a ÷ b at a multiple and its successor otherwise. The adjusted
   dividend also passes the division guard.

**Proved** [Sizes](src/Sizes.antt), [Width](src/Width.antt),
[Table](src/Table.antt), [Writer](src/Writer.antt) and
[Pairs](src/Pairs.antt). For nonzero inputs the bit length leaves two
candidate widths. Check 64 bit positions, 20 powers of ten and all
100 digit pairs. A table access takes 42 moves. Unroll the writer for
both signs at lengths 1 through 19. The digits stay symbolic. Relate
the stores, including a minus sign overwriting a digit, to
`Print.decimal_go`. Zero finishes separately in 1,384 moves.
**Read** rc1 `base/intfuncs.jl:983–1018,1101–1112` and
`crates/verne/base/specs/Print.antt:15–25`.

## How lines are counted

**Ran** `wc -l src/*.antt *.ts`. Count physical proof lines including
imports, comments and blank lines. Omit the 28-line module index,
exports, generated Rattle context and scripts. The two proof generators
themselves take 85 and 92 lines. The table totals 1,310 hand lines and
1,377 generated lines.

* Shared hand lines are Common, Named, Guard, Rounding and Counts.
  Division and Shifts include 13 and 15 shared header lines.
  Individual blocks include their leading blank.
* Floor goes with Fld and Ceiling with Cld. Powers includes the
  literal interface and the coverage result. Inverse covers both
  negative powers.
* String includes Cases, Strings, Sizes, Width, Table, Pairs and String.
  [writer.ts](writer.ts#L1) emits Writer (1,235 lines) and the 34 lines
  marked as generated in Width (31–48 and 82–85) and Table (45–56).

**Guess** for the next similar checked primitive, 26–44 hand lines and
7 generated, using rem and div as bounds. A simple comparison took
19–20 hand lines. Another shift with the same control flow would cost
one row of TypeScript and 15 generated lines. A new loop needs its own
bound and a proof about the memory it touches.
