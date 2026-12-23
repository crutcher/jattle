# Operations of base's driver, for oracle.jl: Julia's Int64 builtins on words, written back as words.

i64(x) = reinterpret(Int64, UInt64(x))
word(x::Int64) = reinterpret(UInt64, x)

# The result as a word, or the exception's name.
outcome(f) = try
    word(f())
catch e
    e isa DivideError ? :DivideError : e isa DomainError ? :DomainError : rethrow()
end

bits(x::Float64) = reinterpret(UInt64, x)

fits64(x) = typemin(Int64) <= x <= typemax(Int64)

# `n` `Int64` words of the natural `v`, the lowest first.
limbs(n, v) = Int64[i64((v >> (64 * (i - 1))) & typemax(UInt64)) for i in 1:Int(n)]

# A `Real` that is only its `decompose`, so that `hash` takes the generic method (hashing.jl:186) on any parts.
struct Decomposed{T<:Integer} <: Real
    num::T
    pow::Int
    den::T
end
Base.decompose(x::Decomposed) = (x.num, x.pow, x.den)

# The `String` key numbered `k`: its bytes, the lowest first, up to the highest that isn't 0.
key_string(k::UInt64) = String(UInt8[(k >> (8 * i)) & 0xff for i in 0:(cld(64 - leading_zeros(k), 8) - 1)])
key_number(s::String) = sum(UInt64(b) << (8 * (i - 1)) for (i, b) in enumerate(codeunits(s)); init = UInt64(0))

# Each word names an operation by its low byte `b`: an insertion, a deletion, a `sizehint!`, a `pop!` or an
# `empty!`, of the key `w >> 8` (when `b ≥ 192`) or `(w >> 8) % 48`.
function dict_run(strs, n, v)
    d = strs ? Dict{String, Int}() : Dict{Int64, Int}()
    key(k) = strs ? key_string(k) : reinterpret(Int64, k)
    for w in reinterpret.(UInt64, limbs(n, v))
        b = w % 256
        c = b % 16
        k = b >= 192 ? w >> 8 : (w >> 8) % 48
        emptying = c == 14 && (w >> 8) % 8 == 0
        if c <= 8 || c == 15 || (c == 14 && !emptying)
            d[key(k)] = 0
        elseif c <= 11
            delete!(d, key(k))
        elseif c == 12
            sizehint!(d, Int((w >> 8) % 100); shrink = (w >> 16) % 2 == 1)
        elseif c == 13
            isempty(d) || pop!(d)
        else
            empty!(d)
        end
    end
    s = d.slots
    hex = isempty(s) ? "-" : bytes2hex(collect(s))
    num(x) = strs ? key_number(x) : reinterpret(UInt64, x)
    ks = [string(num(d.keys[i]), base = 16) for i in eachindex(s) if s[i] >= 0x80]
    join([hex, isempty(ks) ? "-" : join(ks, ","),
          (string(x, base = 16) for x in (d.count, d.ndel, d.maxprobe, d.age, d.idxfloor))...], " ")
end

# The fixed-width integers (#1645), by their code in the `x…` operations: a word cut to the type's width,
# read as the type; a result written back as its word.
const FIXED = (UInt8, Int8, UInt16, Int16, UInt32, Int32, UInt64, Int64, UInt128, Int128)
fixed(k, a) = (T = FIXED[Int(k) + 1]; reinterpret(T, unsigned(T)(a % (big(1) << (8 * sizeof(T))))))
fword(x) = BigInt(reinterpret(unsigned(typeof(x)), x))
fixed_outcome(f) = try
    fword(f())
catch e
    e isa DivideError ? :DivideError : e isa InexactError ? :InexactError : rethrow()
end
fixed_op(op) = (k, a, b, c) -> op(fixed(k, a), fixed(k, b), Int64(c))
# Two integers of any types (#1645, layer 3), by their codes, 10 for `Bool`; a result written as its type's
# code, `.`, and its word; `skip` for two `Bool`s, whose methods are `Bool`'s own.
typed(k, a) = k == 10 ? isodd(a) : fixed(k, a)
typed_result(x) = string(findfirst(==(typeof(x)), FIXED) - 1) * "." * string(fword(x), base = 16)
typed_op(op) = (ka, a, kb, b) -> ka == 10 && kb == 10 ? "skip" : try
    r = op(typed(ka, a), typed(kb, b))
    r isa Bool ? r : typed_result(r)
catch e
    e isa DivideError ? :DivideError : rethrow()
end

const OPS = Dict(
    # Ryu's shortest digits and decimal exponent of a positive finite float; `skip` for the rest.
    "fshort" => (a, b) -> begin
        x = f64(a % (UInt64(1) << 63))
        (iszero(x) || !isfinite(x)) && return "skip"
        d, e = Base.Ryu.reduce_shortest(x)
        string(d) * " " * string(e)
    end,
    "printi" => (a, b) -> bytes2hex(codeunits(string(i64(a)))),
    "printf" => (a, b) -> bytes2hex(codeunits(string(f64(a)))),
    "printb" => (a, b) -> bytes2hex(codeunits(string(a != 0))),
    "printn" => (a, b) -> bytes2hex(codeunits(string(nothing))),
    "frem" => (a, b) -> bits(rem(f64(a), f64(b))),
    "fround" => (a, b) -> bits(round(f64(a))),
    # The intrinsics (#1539), called compiled: Julia's interpreter calls C for them instead (a
    # signalling NaN kept by `ceil_llvm`, `fptosi` of 1e300 is 0), which Verne doesn't follow.
    "frint" => (a, b) -> bits(Core.Intrinsics.rint_llvm(f64(a))),
    "fsqrt" => (a, b) -> bits(Core.Intrinsics.sqrt_llvm(f64(a))),
    "fabs" => (a, b) -> bits(Core.Intrinsics.abs_float(f64(a))),
    "fceil" => (a, b) -> bits(Core.Intrinsics.ceil_llvm(f64(a))),
    "ffloor" => (a, b) -> bits(Core.Intrinsics.floor_llvm(f64(a))),
    "ftrunc" => (a, b) -> bits(Core.Intrinsics.trunc_llvm(f64(a))),
    "fcopysign" => (a, b) -> bits(Core.Intrinsics.copysign_float(f64(a), f64(b))),
    "fptosi" => (a, b) -> word(Core.Intrinsics.fptosi(Int64, f64(a))),
    "fptrunc" => (a, b) -> UInt64(reinterpret(UInt32, Core.Intrinsics.fptrunc(Float32, f64(a)))),
    "toword" => (a, b) -> word(Core.Intrinsics.bitcast(Int64, f64(a))),
    "ofword" => (a, b) -> bits(Core.Intrinsics.bitcast(Float64, i64(a))),
    "ffma" => (a, b, c) -> bits(Core.Intrinsics.fma_float(f64(a), f64(b), f64(c))),
    "fmuladd" => (a, b, c) -> bits(Core.Intrinsics.muladd_float(f64(a), f64(b), f64(c))),
    # `fma(x, y, -(x * y))`: the product's rounding error, exact (two_mul's FMA branch), subnormal too;
    # `skip` when the product is a NaN, whose sign LLVM drops by folding the `-` into a `vfmsub`.
    "ftwomul" => (a, b) -> isnan(f64(a) * f64(b)) ? "skip" : bits(Core.Intrinsics.fma_float(f64(a), f64(b), -(f64(a) * f64(b)))),
    "havefma" => (a, b) -> Core.Intrinsics.have_fma(Float64),
    "iltf" => (a, b) -> i64(a) < f64(b),
    "flti" => (a, b) -> f64(a) < i64(b),
    "ieqf" => (a, b) -> i64(a) == f64(b),
    "feq" => (a, b) -> f64(a) == f64(b),
    "flt" => (a, b) -> f64(a) < f64(b),
    "fle" => (a, b) -> f64(a) <= f64(b),
    "itof" => (a, b) -> bits(Float64(i64(a))),
    "ftoi" => (a, b) -> try
        word(Int64(f64(a)))
    catch e
        e isa InexactError ? :InexactError : rethrow()
    end,
    "fadd" => (a, b) -> bits(f64(a) + f64(b)),
    "fsub" => (a, b) -> bits(f64(a) - f64(b)),
    "fmul" => (a, b) -> bits(f64(a) * f64(b)),
    "fdiv" => (a, b) -> bits(f64(a) / f64(b)),
    "fneg" => (a, b) -> bits(-f64(a)),
    "fpow" => (a, b) -> bits(f64(a)^i64(b)),
    "iadd" => (a, b) -> word(i64(a) + i64(b)),
    "isub" => (a, b) -> word(i64(a) - i64(b)),
    "imul" => (a, b) -> word(i64(a) * i64(b)),
    "ineg" => (a, b) -> word(-i64(a)),
    "inot" => (a, b) -> word(~i64(a)),
    "iand" => (a, b) -> word(i64(a) & i64(b)),
    "ior" => (a, b) -> word(i64(a) | i64(b)),
    "ixor" => (a, b) -> word(i64(a) ⊻ i64(b)),
    "idiv" => (a, b) -> outcome(() -> div(i64(a), i64(b))),
    "irem" => (a, b) -> outcome(() -> rem(i64(a), i64(b))),
    "imod" => (a, b) -> outcome(() -> mod(i64(a), i64(b))),
    "ifld" => (a, b) -> outcome(() -> fld(i64(a), i64(b))),
    "icld" => (a, b) -> outcome(() -> cld(i64(a), i64(b))),
    # `^` called with values: a literal exponent would be `Base.literal_pow`'s (#940).
    "ipow" => (a, b) -> outcome(() -> i64(a)^i64(b)),
    "bpow" => (a, b) -> try
        isodd(a)^i64(b)
    catch e
        e isa DomainError ? :DomainError : rethrow()
    end,
    # A negative power's message, in hex; `-` for a power that has a value.
    "powmsg" => (a, b) -> try
        i64(a)^i64(b)
        "-"
    catch e
        e isa DomainError ? bytes2hex(codeunits(e.msg)) : rethrow()
    end,
    # `hash` (#1543), from a seed `h`: of a `UInt64`, an `Int64` and a `Bool`; `hash_integer` of a signed
    # integer, through `Int64`'s method when it fits and `BigInt`'s when not; `hash_bytes` of `n` bytes of `v`.
    "hashu" => (a, h) -> hash(UInt64(a), UInt64(h)),
    "hashi" => (a, h) -> hash(i64(a), UInt64(h)),
    "hashb" => (a, h) -> hash(isodd(a), UInt64(h)),
    "hashint" => (x, h) -> typemin(Int64) <= x <= typemax(Int64) ?
        Base.hash_integer(Int64(x), UInt64(h)) : Base.hash_integer(x, UInt64(h)),
    "hashbytes" => (n, v, s) -> Base.hash_bytes(UInt8[(v >> (8 * (i - 1))) & 0xff for i in 1:Int(n)], UInt64(s),
        Base.HASH_SECRET),
    # The numeric tower (RFC 08 §2): `hash` of a `Float64`; `decompose` of one, as three words; the generic
    # `Real` method on that `decompose`; a ratio, through `Rational{Int64}`'s method when its parts fit and
    # `Rational{BigInt}`'s when not; any `decompose` (`Decomposed`); and the `BigFloat` `num * 2^pow`.
    "hashf" => (a, h) -> hash(f64(a), UInt64(h)),
    "decf" => (a, b) -> join((string(reinterpret(UInt64, Int64(v)), base = 16) for v in Base.decompose(f64(a))), " "),
    "hashdec" => (a, h) -> invoke(hash, Tuple{Real, UInt}, f64(a), UInt64(h)),
    "hashrat" => (n, d, h) -> iszero(n) && iszero(d) ? "skip" :
        hash(fits64(n) && fits64(d) ? Int64(n) // Int64(d) : n // d, UInt64(h)),
    "hashreal" => (n, p, d, h) -> hash(fits64(n) && fits64(d) ? Decomposed(Int64(n), Int(p), Int64(d)) :
        Decomposed(n, Int(p), d), UInt64(h)),
    "hashbf" => (n, p, h) -> setprecision(BigFloat, max(2, Base.top_set_bit(abs(n)))) do
        hash(ldexp(BigFloat(n), Int(p)), UInt64(h))
    end,
    # A symbol (#1609), its name the base-255 digits of `v`, lowest first, each plus one: `objectid`, which is
    # also the one-argument `hash` (hashing.jl:296), then `hash(s, h)`.
    "hashsym" => (v, h) -> begin
        bs = UInt8[]
        while v > 0
            push!(bs, UInt8(v % 255 + 1))
            v = div(v, 255)
        end
        s = Symbol(String(bs))
        @assert hash(s) == objectid(s)
        string(objectid(s), base = 16) * " " * string(hash(s, UInt64(h)), base = 16)
    end,
    # The folds of collections (#2040): `hash` of a `Char` by its word, a `String` of `n` bytes of `v`, the
    # tuple of `n` `Int64` words of `v`, `Int64 => Float64`, and the `Set` and `Dict(k => ~k)` of those words.
    "hashchar" => (c, h) -> hash(reinterpret(Char, UInt32(c & 0xffffffff)), UInt64(h)),
    "hashstr" => (n, v, h) -> hash(String(UInt8[(v >> (8 * (i - 1))) & 0xff for i in 1:Int(n)]), UInt64(h)),
    "hashtup" => (n, v, h) -> hash(Tuple(limbs(n, v)), UInt64(h)),
    "hashpair" => (a, b, h) -> hash(i64(a) => f64(b), UInt64(h)),
    "hashset" => (n, v, h) -> hash(Set(limbs(n, v)), UInt64(h)),
    "hashdict" => (n, v, h) -> hash(Dict(k => ~k for k in limbs(n, v)), UInt64(h)),
    # The slot table (#2042): a `Dict` with `Int64` keys (`String` keys, for `strs`) after the operations that
    # `n` words of `v` name, then its slots, its full slots' keys in slot order, and its counters.
    "dict" => (strs, n, v) -> dict_run(strs != 0, n, v),
    "ilt" => (a, b) -> i64(a) < i64(b),
    "ishl" => (a, b) -> word(i64(a) << i64(b)),
    "isshr" => (a, b) -> word(i64(a) >> i64(b)),
    "iushr" => (a, b) -> word(i64(a) >>> i64(b)),
    "xadd" => fixed_op((x, y, c) -> fword(x + y)),
    "xsub" => fixed_op((x, y, c) -> fword(x - y)),
    "xmul" => fixed_op((x, y, c) -> fword(x * y)),
    "xneg" => fixed_op((x, y, c) -> fword(-x)),
    "xand" => fixed_op((x, y, c) -> fword(x & y)),
    "xor" => fixed_op((x, y, c) -> fword(x | y)),
    "xxor" => fixed_op((x, y, c) -> fword(x ⊻ y)),
    "xnot" => fixed_op((x, y, c) -> fword(~x)),
    "xdiv" => fixed_op((x, y, c) -> fixed_outcome(() -> div(x, y))),
    "xrem" => fixed_op((x, y, c) -> fixed_outcome(() -> rem(x, y))),
    "xmod" => fixed_op((x, y, c) -> fixed_outcome(() -> mod(x, y))),
    "xfld" => fixed_op((x, y, c) -> fixed_outcome(() -> fld(x, y))),
    "xcld" => fixed_op((x, y, c) -> fixed_outcome(() -> cld(x, y))),
    "xlt" => fixed_op((x, y, c) -> x < y),
    "xeq" => fixed_op((x, y, c) -> x == y),
    "xshl" => fixed_op((x, y, c) -> fword(x << c)),
    "xshr" => fixed_op((x, y, c) -> fword(x >> c)),
    "xushr" => fixed_op((x, y, c) -> fword(x >>> c)),
    "xprint" => fixed_op((x, y, c) -> bytes2hex(codeunits(string(x)))),
    "xshow" => fixed_op((x, y, c) -> bytes2hex(codeunits(repr(x)))),
    # `convert(T, x)` and `rem(x, T)` of a word of the type `from` to the type `to`.
    "yadd" => typed_op(+),
    "ysub" => typed_op(-),
    "ymul" => typed_op(*),
    "yand" => typed_op(&),
    "yor" => typed_op(|),
    "yxor" => typed_op(⊻),
    "ydiv" => typed_op(div),
    "yrem" => typed_op(rem),
    "yfld" => typed_op(fld),
    "ycld" => typed_op(cld),
    "ymod" => typed_op(mod),
    "ylt" => typed_op(<),
    "yeq" => typed_op(==),
    "yshl" => typed_op(<<),
    "yshr" => typed_op(>>),
    "yushr" => typed_op(>>>),
    "xconv" => (to, from, a) -> fixed_outcome(() -> convert(FIXED[Int(to) + 1], fixed(from, a))),
    "xwrap" => (to, from, a) -> fword(rem(fixed(from, a), FIXED[Int(to) + 1])),
)
