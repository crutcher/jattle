# base: proof ledger

What `base` claims, and how each claim stands (#369; the format is `tools/python/proof_ledger.py`'s).

| Id | Claim | Status | Rests on |
|---|---|---|---|
| `base.int64` | the `Int64` builtins are two's complement arithmetic, as Julia's | proved: `add` | |
| `base.power` | `power` is `x ^ p` mod 2^64 (#940) | proved: `power` | |
| `base.pow` | `Int64 ^ Int64` is that power, 1 or -1 for one of those to a negative power, and otherwise a `DomainError` with its text (#940) | proved: `pow` | `base.power` |
| `base.bool-pow` | `Bool ^ Int64` is a `Bool`, and a negative power of `false` a `DomainError` (#940) | proved: `bool_pow` | |
| `base.power-julia` | those are Julia's `^` called with values, the message included | checked: `difftest base ipow`, `difftest base bpow` and `difftest base powmsg` | `base.pow`, `base.bool-pow` |
| `base.float64` | the `Float64` builtins are IEEE binary64, as Julia's | proved: `fadd` | |
| `base.intrinsics` | the float intrinsics are RattleIeee's operations on bits, with Julia's NaN rules on x86 (#1539): `fsqrt`, `fabs`, `fceil`, `ffloor`, `ftrunc`, `fround`, `fptosi`, `fptrunc`, and `bitcast` as `to_word` and `of_word` | proved: `fsqrt` | |
| `base.fma` | `ffma` is RattleIeee's `mul_add` (one rounding of the exact `a * b + c`) with the first NaN operand quieted, `fmuladd` is `ffma`, and `have_fma` is true (#1539) | proved: `ffma` | |
| `base.fma-julia` | those are the reference's `fma_float` and `muladd_float`, compiled; several NaN operands are Any | checked: `difftest base ffma`, and `fmuladd`, `ftwomul`, `havefma` | `base.fma` |
| `base.intrinsics-julia` | those are the reference's intrinsics, compiled | checked: `difftest base fsqrt`, and `frint`, `fabs`, `fceil`, `ffloor`, `ftrunc`, `fcopysign`, `fptosi`, `fptrunc`, `toword`, `ofword` | `base.intrinsics` |
| `base.mixed` | mixed comparisons are IEEE's with the integer's exact value | proved: `int_lt_float` | |
| `base.print` | `print` of an `Int64`, a `Bool`, `nothing` and a `Float64` (shortest digits) | proved: `print_float` | |
| `base.shortest` | the shortest digits read back as the same float (#322) | proved: `shortest` | |
| `base.same` | `same` is `===` | proved: `same` | |
| `base.same-bytes` | `same_bytes` is equality of byte strings (a symbol's name, #740), symmetric and transitive as `===` needs | proved: `same_bytes` | |
| `base.lookup-of` | `values::lookup_of` is `specs.lookup_of`, the type by which a call looks a value up, as a `MethodError` lists its arguments' (#1004): `Core.TypeEgal{T}` for a type `T`, `Core.TypeofBottom` for `Union{}`, and any other value's `type_of`, in which a type, inside a tuple too, is its kind (`kind_text`) | proved: `lookup_of` | |
| `base.text` | `string` and `str_bytes` are `specs.str` and `specs.str_of` (#744); `print_char` writes a `Char`'s bytes, `p.char_bytes` (its top byte, then each next while a byte below it is set); a string is `===` by its bytes, a character by its word, and `identical`'s laws hold of both | proved: `print_char` | `base.same`, `base.same-bytes` |
| `base.hash-mix` | `mix` is `hash_mix` (base/hashing.jl:53 at v1.14.0-rc1, `specs/Hashing.antt`, #1543): the 128-bit product's high and low words, xored | proved: `mix` | |
| `base.hash-word` | `hash_uint64` is `hash` of a `UInt64`, and of an `Int64` by its word (hashing.jl:75-76) | proved: `hash_uint64` | |
| `base.hash-bool` | `hash_bool` is `hash` of a `Bool`, through `Int64` (hashing.jl:77) | proved: `hash_bool` | `base.hash-word` |
| `base.hash-bytes` | `hash_bytes` is rapidhash as hashing.jl:410-480 computes it on a byte array | proved: `hash_bytes` | `base.hash-mix` |
| `base.hashing` | `hash_integer` is `_hash_integer` (hashing.jl:146-159): the magnitude's little-endian bytes, at least one, hashed from the seed with the sign xored in | proved: `hash_integer` | `base.hash-bytes` |
| `base.hashing-julia` | those transcriptions are Julia's `hash`, bit for bit | checked: `difftest base hashu`, `difftest base hashi`, `difftest base hashb`, `difftest base hashint` and `difftest base hashbytes` | `base.hash-word`, `base.hash-bool`, `base.hashing` |
| `base.julia` | the builtins are Julia's | checked: `difftest base iadd`, and the other ops of `difftest base` | |
| `base.marks` | every function ends and never panics, but those that state an exemption with its reason (`#[partial]` for a printer or a test, `panics_only_if` for an abort by design); a caller's proof uses both | proved: `marks` | |
| `base.exception-kind` | `Exception::kind` is an exception's Julia type, `specs.exception_kind` (MethodError's three printings and TypeError's two each one kind) | proved: `Exception::kind` | |
| `base.throws` | `base_testing`'s `throws(kind)` builds the matcher of an outcome that threw an exception of that kind | proved: `throws` | |
| `base.throws-that` | `throws_that(m)` builds the matcher of an outcome that threw an exception whose kind `m` matches | proved: `throws_that` | |
| `base.thrown` | `thrown(m)` builds the matcher of an outcome that threw an exception `m` matches | proved: `thrown` | |
| `base.returns` | `returns(m)` builds the matcher of an outcome that returned a value `m` matches | proved: `returns` | |
