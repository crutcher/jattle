# base: proof ledger

What `base` claims, and how each claim stands (#369; the format is `tools/typescript/src/proof_ledger.ts`'s).

| Id | Claim | Status | Rests on |
|---|---|---|---|
| `base.int64` | the `Int64` builtins are two's complement arithmetic, as Julia's | proved: `add` | |
| `base.int64-of-signed` | `of_signed` is the `Int64` word of a sign and a magnitude, two's complement (`specs/Int64.antt`) | proved: `of_signed` | |
| `base.word` | `word`'s functions are Julia's integer intrinsics and its methods on a `BitInteger` at every width, `u8` to `u128`, signed or not (`specs/Intrinsics.antt`, #1645): `zero`, `shl_int`, `lshr_int`, `ashr_int`, `sdiv_int`, `srem_int`, `div`, `rem`, `fld`, `cld`, `modulo`, `less`, `shl`, `shr`, `ushr`, `value`, `wrap`, `fits`, `convert`, each over any `Word`, and each instance's methods at its width; and `Int64`'s specs are these at 64 bits, signed | proved: `word::div` | |
| `base.word-julia` | those are Julia's at each of the ten types: wrapping arithmetic, the divisions with `DivideError`, `<`, shifts by any `Int64` count, `convert` with `InexactError` and `rem(x, T)` | checked: `difftest base xadd`, and the other `x` operations of `difftest base` | `base.word` |
| `base.ints` | `ints`' functions are Julia's methods on two integers of any of the ten types or `Bool` (`specs/Intrinsics.antt`'s last part, #1645): `arith`, `divs` (with `mixed_divs` and `divs_at`), `lt`, `eq`, `shift`, `unary`, `convert_at`, `value_of`, `wrap_at`, `to_int64`; `values`' `typed` and `of_typed` are `specs.typed` and `specs.of_typed` | proved: `divs` | `base.word` |
| `base.ints-julia` | those are Julia's on every pair of types: promotion, the mixed-signedness divisions, `Bool` operands, comparisons by value, shifts by counts of any type | checked: `difftest base yadd`, `difftest base ydiv`, `difftest base ymod`, `difftest base ylt`, `difftest base yshl` | `base.ints` |
| `base.print-word` | `print_word` writes a word of any width as `print` does, signed or not (`p.print_word`), through `push_decimal_wide`; `show_hex` writes `0x` and the low hex digits, as `show` writes an unsigned word (#1645) | proved: `print_word` | `base.word` |
| `base.print-word-julia` | those are Julia's `string(x)` and `repr(x)` at each of the ten types | checked: `difftest base xprint`, `difftest base xshow` | `base.print-word` |
| `base.wide` | `wide` and `halves` go between a 128-bit word and the two halves `Int128` and `UInt128` hold | proved: `wide` | |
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
| `base.type-ref` | a type value's handle is in the Stage A store or the open one (#1236): `same_ref` is `specs.same_ref`, symmetric and transitive (`same_ref-symm`, `same_ref-trans`) | proved: `same_ref` | `base.same` |
| `base.stage-type` | `stage_type(h, shown)` is the Stage A type value `specs.typ (specs.ty_a h) shown` | proved: `stage_type` | `base.type-ref` |
| `base.same-bytes` | `same_bytes` is equality of byte strings (a symbol's name, #740), symmetric and transitive as `===` needs | proved: `same_bytes` | |
| `base.lookup-of` | `values::lookup_of` is `specs.lookup_of`, the type by which a call looks a value up, as a `MethodError` lists its arguments' (#1004): `Core.TypeEgal{T}` for a type `T`, `Core.TypeofBottom` for `Union{}`, and any other value's `type_of`, in which a type, inside a tuple too, is its kind (`kind_text`) | proved: `lookup_of` | |
| `base.text` | `string` and `str_bytes` are `specs.str` and `specs.str_of` (#744); `print_char` writes a `Char`'s bytes, `p.char_bytes` (its top byte, then each next while a byte below it is set); a string is `===` by its bytes, a character by its word, and `identical`'s laws hold of both | proved: `print_char` | `base.same`, `base.same-bytes` |
| `base.hash-mix` | `mix` is `hash_mix` (base/hashing.jl:53 at v1.14.0-rc1, `specs/Hashing.antt`, #1543): the 128-bit product's high and low words, xored | proved: `mix` | |
| `base.hash-word` | `hash_uint64` is `hash` of a `UInt64`, and of an `Int64` by its word (hashing.jl:75-76) | proved: `hash_uint64` | |
| `base.hash-bool` | `hash_bool` is `hash` of a `Bool`, through `Int64` (hashing.jl:77) | proved: `hash_bool` | `base.hash-word` |
| `base.hash-bytes` | `hash_bytes` is rapidhash as hashing.jl:410-480 computes it on a byte array | proved: `hash_bytes` | `base.hash-mix` |
| `base.hashing` | `hash_integer` is `_hash_integer` (hashing.jl:146-159): the magnitude's little-endian bytes, at least one, hashed from the seed with the sign xored in | proved: `hash_integer` | `base.hash-bytes` |
| `base.hash-float` | `hash_float64` is `hash` of a `Float64` (hashing.jl:113-123): a whole value in `Int64` or `UInt64` hashes as that word, NaN as `hx_NaN`, the rest by their bits | proved: `hash_float64` | `base.hash-word` |
| `base.decompose` | `decompose_float64` is `decompose` of a `Float64` (float.jl:671-680), as three `Int64` words | proved: `decompose_float64` | |
| `base.hash-real` | `hash_real` is the generic `hash(x::Real)` (hashing.jl:186-230) on `decompose`'s three parts, of any size: a whole value in a word hashes as that word, a float's value as that float, the rest by `hash_integer` of `den`, then of `num`, mixed with the power | proved: `hash_real` | `base.hash-float`, `base.hashing` |
| `base.hash-real-small` | `hash_real_small` is `hash_real` on parts of at most 128 bits | proved: `hash_real_small` | `base.hash-real` |
| `base.memhash` | `memhash` is src/support/hashing.c's `memhash`: the second word of MurmurHash3_x64_128 (MurmurHash3.c:217-307) from the seed `0xcafe8881` (#1609), and `int64hash` is hashing.c's (`inthash` on 64 bits) | proved: `memhash` | |
| `base.memhash-seed` | `memhash_seed` is hashing.c's `memhash_seed` (hashing.c:67-78): MurmurHash3_x64_128's second word from any seed; `memhash` is it from `0xcafe8881`, and a `String`'s `objectid` from `0xedc3b677` (builtins.c:552-554) | proved: `memhash_seed` | |
| `base.symbol-id` | `symbol_id` is `objectid` of a `Symbol`, the hash `jl_symbol` stores (`hash_symbol`, symbol.c:23-28: `inthash(-(memhash ^ 0xaaaaaaaaaaaaaaaa))`), and so its one-argument `hash` (hashing.jl:296); `hash_symbol` is `hash(s, h) = hash(objectid(s), h)` (hashing.jl:46) | proved: `hash_symbol` | `base.memhash`, `base.hash-word` |
| `base.hash-char` | `hash_char` is `hash(x::Char, h)` (char.jl:265-266, #2040): the code word plus `0xd4d64234` in 64 bits, shifted up 32, xored with the seed, then `hash_finalizer` | proved: `hash_char` | `base.hash-word` |
| `base.hash-string` | `hash_string` is `hash(s::String, h)` (hashing.jl:666-668): `hash_bytes`' pointer method, which reads the bytes the array method reads at the same places (`hs.hash_string`, by reading the two bodies; the difftest's `hashstr` checks it) | proved: `hash_string` | `base.hash-bytes` |
| `base.hash-tuple` | `hash_tuple` is `hash(t::Tuple, h)` (tuple.jl:606-615) over any `ElemHash`: from `h ⊻ tuplehash_seed`, the last element first, each by its own rule | proved: `hash_tuple` | |
| `base.hash-pair` | `hash_pair` is `hash(::Pair, h)` (pair.jl:44-47): `first`, then `second`, from `h ⊻ 0x94cb2bb20a28ce96` | proved: `hash_pair` | |
| `base.hash-named-tuple` | `hash_named_tuple` is `hash(::NamedTuple, h)` (namedtuple.jl:250): the names tuple's `objectid` xored with the values' tuple hash | proved: `hash_named_tuple` | `base.hash-tuple` |
| `base.hash-dict` | `hash_dict` is `hash(::AbstractDict, h)` (abstractdict.jl:540-548): `hasha_seed` xored with each entry's `hash(k, hash(v))`, then `hash` of that word | proved: `hash_dict` | `base.hash-word` |
| `base.hash-set` | `hash_set` is `hash(::AbstractSet, h)` (set.jl:697-704): `hashs_seed` xored with each element's `hash(x)`, then `hash` of that word | proved: `hash_set` | `base.hash-word` |
| `base.slot-fresh` | `fresh` is `Dict()`'s table (dict.jl:77-80): no slots, `idxfloor` and `popcursor` 1 | proved: `fresh` | |
| `base.slot-nxt` | `nxt` is the next slot, wrapping (`(index & (sz-1)) + 1`, dict.jl:259) | proved: `nxt` | |
| `base.slot-hashindex` | `hashindex` is `hashindex` (dict.jl:128-133): a hash's home slot, in the table | proved: `hashindex` | |
| `base.slot-shorthash7` | `shorthash7` is `_shorthash7` (dict.jl:123): the hash's top 7 bits with the high bit set | proved: `shorthash7` | |
| `base.slot-tablesz` | `tablesz` is `_tablesz` (abstractdict.jl:587): at least 16, rounded up to a power of two | proved: `tablesz` | |
| `base.slot-find` | `find` is `ht_keyindex` (dict.jl:241-268): the slot of the key whose hash and match are given, or 0, probing at most `maxprobe + 1` slots | proved: `find` | |
| `base.slot-probe` | `probe` is `ht_keyindex2_shorthash!`'s search (dict.jl:270-322): the key's slot, or the first free slot and the new `maxprobe`, or full past `maxallowed` | proved: `probe` | |
| `base.slot-rehash` | `rehash` is `rehash!` (dict.jl:139-194): every full slot moved, in slot order, into a table of `tablesz(newsz)` slots, its byte kept; none past 2^40 slots | proved: `rehash` | |
| `base.slot-insert` | `insert` is `setindex!` on the table (dict.jl:358-370): `Existing` for a key already there, else `Added`, growing when `(count + ndel) * 3 > sz * 2`, and by 4 (2 past 64,000 keys) when the probe is full | proved: `insert` | |
| `base.slot-delete-at` | `delete_at` is `_delete!` (dict.jl:631-656): the slot emptied with the tombstones before it when the next slot is empty, else a tombstone | proved: `delete_at` | |
| `base.slot-delete` | `delete` is `delete!(h, key)` (dict.jl:681-687): `find`, then `delete_at` when the key is there | proved: `delete` | |
| `base.slot-skip` | `skip_deleted` is `skip_deleted` (dict.jl:689-697): the first full slot from `i`, or 0 | proved: `skip_deleted` | |
| `base.slot-pop` | `pop` is `pop!(h)` on the table (dict.jl:620-629): the first full slot from `popcursor`, else from `idxfloor`, deleted | proved: `pop` | |
| `base.slot-empty` | `empty` is `empty!` (dict.jl:224-238): every slot empty, the size kept | proved: `empty` | |
| `base.slot-sizehint` | `sizehint` is `sizehint!(d, n; shrink)` (dict.jl:196-204): a rehash to `tablesz(cld(3n, 2))` for `n` at least `count`, at most `max_values`, unless the size stays (or, without `shrink`, is already larger) | proved: `sizehint` | |
| `base.slot-table-julia` | those are Julia's `Dict` table, slot for slot: after any sequence of insertions, deletions, `sizehint!`s, `pop!`s and `empty!`s, with `Int64` or `String` keys, the slot bytes, the keys in slot order, `count`, `ndel`, `maxprobe`, `age` and `idxfloor` are Julia's | checked: `difftest base dict` | `base.slot-fresh`, `base.slot-hashindex`, `base.slot-shorthash7`, `base.slot-tablesz`, `base.slot-find`, `base.slot-probe`, `base.slot-rehash`, `base.slot-insert`, `base.slot-delete-at`, `base.slot-delete`, `base.slot-skip`, `base.slot-pop`, `base.slot-empty`, `base.slot-sizehint` |
| `base.symbol-hash-julia` | those are Julia's `objectid` and `hash` of a `Symbol`, bit for bit, on any name without NUL | checked: `difftest base hashsym` | `base.symbol-id` |
| `base.hashing-julia` | those transcriptions are Julia's `hash`, bit for bit, across the numeric tower: `Int64`, `Bool`, `Float64`, `BigInt`, `Rational` and `BigFloat` agree wherever the values are equal | checked: `difftest base hashu`, `difftest base hashi`, `difftest base hashb`, `difftest base hashint`, `difftest base hashbytes`, `difftest base hashf`, `difftest base decf`, `difftest base hashdec`, `difftest base hashrat`, `difftest base hashreal` and `difftest base hashbf` | `base.hash-word`, `base.hash-bool`, `base.hashing`, `base.hash-float`, `base.decompose`, `base.hash-real` |
| `base.objectid` | `objectid`'s word-level parts are the C's at v1.14.0-rc1 (#1610): `bswap64`, `bitmix`, `int32hash`, `bits_hash`, a type name's hash (`typename_hash`, datatype.c:85), `typekey_hash` and its steps (`key_mix`, `key_finish`, `nonzero`), `type_hash`'s `Union`, `TypeEgal` and value cases (`union_key`, `typeegal_key`, `value_key`), `hash_svec` (`svec_fold`), a `DataType`'s cold `objectid` (`datatype_oid`) and `immut_id_`'s cases (`immut_empty`, `immut_bits`, `immut_fields`) | proved: `typename_hash` | `base.symbol-id` |
| `base.objectid-julia` | those give rc1's `objectid` of types without parameters and of bits values | checked: `types_and_values_have_julias_ids` and `words_mix_as_the_c_does`, values rc1 printed | `base.objectid` |
| `base.julia` | the builtins are Julia's | checked: `difftest base iadd`, and the other ops of `difftest base` | |
| `base.marks` | every function ends and never panics, but those that state an exemption with its reason (`#[partial]` for a printer or a test, `panics_only_if` for an abort by design); a caller's proof uses both | proved: `marks` | |
| `base.exception-kind` | `Exception::kind` is an exception's Julia type, `specs.exception_kind` (MethodError's three printings and TypeError's two each one kind) | proved: `Exception::kind` | |
| `base.throws` | `base_testing`'s `throws(kind)` builds the matcher of an outcome that threw an exception of that kind | proved: `throws` | |
| `base.throws-that` | `throws_that(m)` builds the matcher of an outcome that threw an exception whose kind `m` matches | proved: `throws_that` | |
| `base.thrown` | `thrown(m)` builds the matcher of an outcome that threw an exception `m` matches | proved: `thrown` | |
| `base.returns` | `returns(m)` builds the matcher of an outcome that returned a value `m` matches | proved: `returns` | |
