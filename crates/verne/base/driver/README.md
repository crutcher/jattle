# base_driver_unproved: base's builtins, a line at a time

Runs [`base`](..)'s builtins on lines of standard input, for the differential test against Julia
([`tools/typescript/src/difftest.ts`](../../../../tools/typescript/src/difftest.ts) `base`). The builtins are proved; this driver is
unproved because it only reads and writes.

## Running it

```sh
bazel build //crates/verne/base/driver:base_driver_unproved
printf 'idiv 8000000000000000 ffffffffffffffff\nisshr fffffffffffffff8 1\n' | bazel-bin/crates/verne/base/driver/base_driver_unproved
# DivideError
# fffffffffffffffc
```

- **Input:** one operation a line, `op a b` (`op a b c` for `ffma` and `fmuladd`), with each operand an `Int64` as its word, or a
  `Float64` as its bits, in hex.
  - `fadd`, `fsub`, `fmul`, `fdiv`, `fneg` (`fneg` ignores `b`), `frem`, `fround` (ignores `b`)
  - the intrinsics (#1539), each against `Core.Intrinsics`' function called compiled, and ignoring `b`
    but for `fcopysign`: `frint`, `fsqrt`, `fabs`, `fceil`, `ffloor`, `ftrunc`, `fcopysign`; `fptosi`
    (a word); `fptrunc` (a Float32's pattern, as a word); `toword` and `ofword` (`bitcast`)
  - `ffma`, `fmuladd`: `op a b c`, three operands; `ftwomul` (`fma(a, b, -(a * b))`, the product's
    rounding error, or `skip` when the product is a NaN, whose sign LLVM drops by folding the `-` into
    a `vfmsub`); `havefma` (`1`)
  - `fpow` (float bits, and an `Int64` word): `x^n`, or `refused` where `fpow` doesn't cover `n`
  - `fshort` (`b` ignored): the shortest digits of the float with `a`'s bits and no sign, and its
    decimal exponent, in decimal: `d e`; `skip` for zero, an infinity or a NaN
  - `printi` (a word), `printb` (`a != 0`), `printn`, `printf` (float bits): the printed bytes, in hex
  - `iltf` (`i < x`), `ieqf` (`i == x`) of a word and float bits, and `flti` (`x < i`)
  - `feq`, `flt`, `fle`; `itof` (`Float64(a)` of a word) and `ftoi` (`Int64(a)` of float bits); both ignore `b`
  - `iadd`, `isub`, `imul`, `ineg`, `inot`, `iand`, `ior`, `ixor` (`ineg` and `inot` ignore `b`)
  - `idiv`, `irem`, `imod`, `ifld`, `icld`
  - `ipow`, and `bpow` (`a`'s low bit, a `Bool`, to the power `b`): `^` called with values
  - `powmsg`: the message of `ipow`'s `DomainError`, its bytes in hex, or `-` when there is a value
  - `ilt`
  - `ishl`, `isshr`, `iushr` (`b` is the count)
  - `hashu`, `hashi` (`hash` of a word, as a `UInt64` and as an `Int64`) and `hashb` (`a`'s low bit, a
    `Bool`), each from the seed `b` (#1543)
  - `hashint x h`: `Base.hash_integer(x, h)` of a signed integer of any size, `-` before a negative one
  - `hashbytes n v s`: `Base.hash_bytes` of `n` bytes of `v`, the lowest first, from the seed `s` (four words)
  - `hashf`: `hash` of the float whose bits are `a`, from the seed `b`; `decf`: `decompose` of it, as three
    `Int64` words; `hashdec`: the generic `hash(::Real)` on that `decompose` (Julia `invoke`s it)
  - `hashrat n d h`: `hash(n // d)` of signed integers of any size, in lowest terms (`skip` for 0//0);
    Julia uses `Rational{Int64}`'s method when the parts fit, `Rational{BigInt}`'s when not
  - `hashreal n p d h`: the generic `hash(::Real)` of any `decompose` `(n, p, d)`, through a `Real` that
    is only its parts; `hashbf n p h`: `hash` of the `BigFloat` `n * 2^p` at `n`'s precision
  - `hashsym v h` (#1609): the `Symbol` whose name is the base-255 digits of `v`, lowest first, each plus
    one (so never NUL, and a name can't end in byte 1): its `objectid` (also its one-argument `hash`), then
    `hash(s, h)`, as two words
  - `hashchar c h` (#2040): `hash` of the `Char` whose word is `c`'s low 32 bits (any pattern, valid or
    not); `hashstr n v h`: `hash` of the `String` of `n` bytes of `v`, the lowest first
  - `hashtup n v h`: `hash` of the tuple of `n` `Int64` words of `v`, the lowest first; `hashset n v h` and
    `hashdict n v h`: of the `Set` of those words and the `Dict(k => ~k)` over them (repeats collapse);
    `hashpair a b h`: of `i64(a) => f64(b)`
  - `dict strs n v` (#2042): a `Dict` with `Int64` keys (`String` keys when `strs` isn't 0) after the
    operations that `n` words of `v` name, the lowest first. A word's low byte `b` picks an insertion
    (`b % 16` up to 8, 15, or 14 when `(w >> 8) % 8` isn't 0), a deletion (9 to 11), `sizehint!` of
    `(w >> 8) % 100` with `shrink` from bit 16 (12), `pop!` (13) or `empty!` (14); the key is `w >> 8` when
    `b ≥ 192`, else `(w >> 8) % 48`, and the `String` key numbered `k` is `k`'s bytes, the lowest first, up to
    its highest that isn't 0. It writes the slot bytes in hex (`-` for none), the keys of the full slots in
    slot order (`-` for none), then `count`, `ndel`, `maxprobe`, `age` and `idxfloor`
- **Output:** the result as a word in hex (a float's bits), `1` or `0` for `ilt`, `bpow`, `havefma` and the float
  comparisons, `skip` for `ftwomul` of a NaN product, two words for `hashsym`, or `DivideError`, `DomainError` or `InexactError`.
- **A line of fewer than three words gives no output line,** so the answers no longer line up with
  the input; `difftest.ts` stops when the counts differ.
- **Exit code:** 1 if reading or writing fails, and 0 otherwise.

## How it is checked

- **Tests** (`src/tests.rt`, #1189): `main` is a thin host over `respond`, the driver's answer to its
  whole input, and the tests check `respond` on cases from the regression file, against what the driver
  wrote for them when the difftest agreed with Julia.
- **Unproved,** and tested only through the differential test.
- **The oracle,** [`tools/julia/difftest/base.jl`](../../../../tools/julia/difftest/base.jl), reinterprets the words
  as `Int64` and applies Julia's own operators. It calls an intrinsic from a closure, so that the call is
  compiled: Julia's interpreter, which runs some top-level code, calls C for an intrinsic instead, and
  there `ceil_llvm` keeps a signalling NaN and `fptosi` of 1e300 is 0.
- **The operation tables:** `tools/typescript/src/difftest_gens.test.ts` checks that this driver's operations
  are those of [`tools/typescript/lib/difftest_gens/base.ts`](../../../../tools/typescript/lib/difftest_gens/base.ts)'s `CRATE`
  and of `base.jl`.
