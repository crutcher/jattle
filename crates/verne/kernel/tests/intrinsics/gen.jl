# julia -O1 --startup-file=no gen.jl WALK_JL IMAGE CASES [SEED [SCALE]]
# Writes rc1's image with the types the cases use, and then every case with rc1's answer: from compiled code, or with `RUNTIME=1`
# from its C functions, each called through a value in a global that isn't constant.
using Random
const WALK, IMAGE, CASES = ARGS[1], ARGS[2], ARGS[3]
const RNG = Xoshiro(length(ARGS) > 3 ? parse(Int, ARGS[4]) : 1)
"Ask rc1's C versions, not its compiled code."
const RUNTIME = get(ENV, "RUNTIME", "") == "1"
# `PART=i/n` writes every n-th group only, so that n processes can share the work
const PART, PARTS = parse.(Int, split(get(ENV, "PART", "0/1"), "/"))
const SCALE = length(ARGS) > 4 ? parse(Float64, ARGS[5]) : 1.0

const FZ = Module(:IntrinsicsFuzz)
for w in (24, 40, 48, 72, 136, 256)
    Core.eval(FZ, :(primitive type $(Symbol("I", w)) $w end))
end
const I24, I40, I48 = FZ.I24, FZ.I40, FZ.I48
const I72, I136, I256 = FZ.I72, FZ.I136, FZ.I256
const BF = Core.BFloat16
const INTS = Any[Bool, Int8, UInt8, Int16, Int32, Int64, UInt64, Int128, I24, I40, I48, I72, I136, I256]
const FLOATS = Any[Float16, BF, Float32, Float64]
const PTRS = Any[Ptr{Int8}, Ptr{Nothing}]
const OBJECTS = Any[Bool, Int8, UInt8, Int16, UInt16, Int32, UInt32, Int64, UInt64, Int128, UInt128,
                    I24, I40, I48, I72, I136, I256, Float16, BF, Float32, Float64, Char, PTRS...]
append!(OBJECTS, Any[Tuple{T,Bool} for T in OBJECTS[1:24]])
const NTYPES = length(OBJECTS)
# objects for the error cases
append!(OBJECTS, Any["a", 1, Integer, Ptr, nothing, Int])

const INDEX = IdDict{Any,Int}()
for (i, x) in enumerate(OBJECTS)
    haskey(INDEX, x) || (INDEX[x] = i - 1)
end

let m = Module(:KernelExport)
    Base.include(m, WALK)
    Core.eval(m, :(write_image($IMAGE, $(copy(OBJECTS)))))
end


# `jl_datatype_nbits`: a primitive type takes a power of two of bytes, and its layout counts the bits it doesn't use
function nbits(T)
    l = unsafe_load(Ptr{Base.DataTypeLayout}(T.layout))
    8 * Int(l.size) - Int((l.flags >> 8) & 0x7f)
end

# ---- Inputs, as `BigInt` bit patterns

rnd(n) = BigInt(rand(RNG, UInt128)) << 128 % (big(1) << n) + BigInt(rand(RNG, UInt128)) % (big(1) << n)
wrap(x, n) = mod(x, big(1) << n)

function int_pattern(n)
    r = rand(RNG, 1:10)
    r == 1 && return wrap(big(rand(RNG, -3:3)), n)
    r == 2 && return wrap(rand(RNG, (big(1), big(-1))) * (big(1) << (n - 1)) + rand(RNG, -2:1), n)
    r == 3 && return wrap((big(1) << rand(RNG, 0:n-1)) + rand(RNG, -1:1), n)
    r == 4 && return wrap(-((big(1) << rand(RNG, 0:n-1)) + rand(RNG, -1:1)), n)
    r == 5 && return wrap(big(rand(RNG, -300:300)), n)
    r in (6, 7) && return rnd(n)
    r == 8 && return rnd(rand(RNG, 1:n))
    r == 9 && return wrap(-rnd(rand(RNG, 1:n)), n)
    # around a float's rounding point: a short significand with a bit half a unit below it
    p = rand(RNG, (8, 11, 24, 53))
    top = (big(1) << p) + rnd(p)
    s = rand(RNG, 0:max(0, n - p - 1))
    wrap(rand(RNG, (1, -1)) * ((top << s) + (s > 0 ? (big(1) << (s - 1)) : big(0)) + rand(RNG, -1:1)), n)
end

# an operand related to the first: equal, a neighbour, its negation
function int_near(x, n)
    r = rand(RNG, 1:8)
    r == 1 && return x
    r == 2 && return wrap(x + rand(RNG, -1:1), n)
    r == 3 && return wrap(-x, n)
    int_pattern(n)
end

fmt(T) = T === Float16 ? (5, 10) : T === BF ? (8, 7) : T === Float32 ? (8, 23) : (11, 52)

# the pattern of a `Float64` rounded into format (e, m), and neighbours of it
function near_value(v::Float64, e, m)
    bias = (1 << (e - 1)) - 1
    s = signbit(v) ? big(1) << (e + m) : big(0)
    a = abs(v)
    a == 0 && return s
    k = exponent(a)
    k > bias && return s + (big((1 << e) - 1) << m) - rand(RNG, 0:1)
    frac = k >= 1 - bias ? big(round(BigInt, ldexp(a, m - k))) + (big(k + bias - 1) << m) : big(round(BigInt, ldexp(a, m - (1 - bias))))
    wrap(s + frac + rand(RNG, -2:2), e + m + 1)
end

function float_pattern(T)
    e, m = fmt(T)
    n = e + m + 1
    bias = (1 << (e - 1)) - 1
    sgn = big(rand(RNG, 0:1)) << (n - 1)
    allones = big((1 << e) - 1) << m
    r = rand(RNG, 1:16)
    r == 1 && return sgn
    r == 2 && return sgn + allones
    r == 3 && return sgn + allones + rand(RNG, (big(1), big(1) << (m - 1), (big(1) << (m - 1)) + 1, (big(1) << m) - 1, big(2)))
    r == 4 && return sgn + allones + 1 + rnd(m) % ((big(1) << m) - 1)
    r == 5 && return sgn + rand(RNG, (big(1), big(2), (big(1) << m) - 1, big(1) << m, (big(1) << m) + 1))
    r == 6 && return sgn + rnd(m)
    r == 7 && return sgn + allones - rand(RNG, 1:3)
    r == 8 && return rnd(n)
    r == 9 && return near_value(rand(RNG, (1.0, -1.0, 0.5, -0.5, 1.5, -1.5, 2.5, -2.5, 3.5, 2.0, -2.0, 0.25, 0.75, 10.0, -7.0)), e, m)
    r == 10 && return near_value(rand(RNG, -1000:1000) + rand(RNG, (0.0, 0.5, 0.25)), e, m)
    r == 11 && return near_value(rand(RNG, (1.0, -1.0)) * ldexp(1.0, rand(RNG, (7, 8, 15, 16, 23, 24, 31, 32, 52, 53, 62, 63, 64, 71, 72, 127, 128, 135, 136, 255, 256))) + rand(RNG, (-1.0, 0.0, 0.5, 1.0)), e, m)
    r == 12 && return near_value(rand(RNG, (65504.0, 65520.0, -65520.0, 2147483647.0, -2147483648.0, 2147483648.0, 4294967296.0, -129.0, -128.0, 127.0, 128.0, 255.0, 256.0, -1.0)), e, m)
    # exponents near one, so that sums round and cancel
    sgn + (big(clamp(bias + rand(RNG, -3:(r == 13 ? 3 : 80)), 0, (1 << e) - 2)) << m) + rnd(m)
end

# a wider float near a halfway point of the narrow format `N`: what `fptrunc` rounds
function halfway_pattern(W, N)
    e, m = fmt(W)
    ne, nm = fmt(N)
    x = float_pattern(N)
    wide = widen_bits(x, ne, nm, e, m)
    extra = m - nm
    wrap(wide + (big(1) << (extra - 1)) * rand(RNG, 0:1) + rand(RNG, -2:2), e + m + 1)
end
function widen_bits(x, ne, nm, e, m)
    s = (x >> (ne + nm)) << (e + m)
    ex = (x >> nm) % (1 << ne)
    fr = x % (big(1) << nm)
    ex == (1 << ne) - 1 && return s + (big((1 << e) - 1) << m) + (fr << (m - nm))
    ex == 0 && return s + fr
    s + (big(ex - ((1 << (ne - 1)) - 1) + ((1 << (e - 1)) - 1)) << m) + (fr << (m - nm))
end

pattern(T) = T in FLOATS ? float_pattern(T) : int_pattern(nbits(T))

# ---- Values and their bytes

function value(::Type{T}, x::BigInt) where {T}
    T === Bool && return isodd(x)
    buf = zeros(UInt8, sizeof(T))
    for i in 1:sizeof(T)
        buf[i] = UInt8((x >> (8 * (i - 1))) % 256)
    end
    GC.@preserve buf unsafe_load(Ptr{T}(pointer(buf)))
end

# a primitive value's bytes, with the bits above its width cleared (they aren't part of the value)
function bytes_of(y)
    T = typeof(y)
    r = Ref(y)
    b = GC.@preserve r [unsafe_load(Ptr{UInt8}(Base.unsafe_convert(Ptr{T}, r)), i) for i in 1:sizeof(T)]
    n = T === Bool ? 8 : nbits(T)
    for i in 1:length(b)
        left = n - 8 * (i - 1)
        left < 8 && (b[i] &= left <= 0 ? 0x00 : UInt8((1 << left) - 1))
    end
    b
end

# ---- Answers

const OUT = open(CASES, "w")
str(io, s) = (write(io, UInt32(ncodeunits(s))); write(io, s))
write(OUT, UInt32(length(OBJECTS)))
foreach(x -> str(OUT, string(x)), OBJECTS)
f64(x) = x isa Float64 ? x : Core.Intrinsics.fpext(Float64, x)

function answer(io, y)
    if y isa Tuple
        write(io, 0x00, UInt16(INDEX[typeof(y)]))
        write(io, bytes_of(y[1]))
        write(io, UInt8(y[2]))
    else
        write(io, 0x00, UInt16(INDEX[typeof(y)]))
        write(io, bytes_of(y))
    end
end

function raised(io, e)
    if e isa DivideError
        write(io, 0x01)
    elseif e isa ErrorException
        write(io, 0x02); str(io, e.msg)
    elseif e isa TypeError
        write(io, 0x03); str(io, string(e.func, "|", e.context, "|", e.expected, "|", typeof(e.got)))
    elseif e isa ArgumentError
        write(io, 0x04); str(io, e.msg)
    else
        write(io, 0x05); str(io, sprint(showerror, e))
    end
end

function drive(f::F, refs, cols, n) where {F}
    for i in 1:n
        map((r, c) -> (r[] = c[i]; nothing), refs, cols)
        for c in cols
            # an object that the image carries isn't written again
            isprimitivetype(eltype(c)) && write(OUT, bytes_of(c[i]))
        end
        try
            answer(OUT, f(refs...))
        catch e
            raised(OUT, e)
        end
    end
end

const COUNTER = Ref(0)
const GROUPS = Ref(0)

# One group: an intrinsic, the type it takes as a literal (or `nothing`), and a column of values per argument.
# The call is compiled in a function of its own, which reads its operands from `Ref`s.
function group(name::Symbol, lit, cols::Vector...)
    n = length(cols[1])
    fname = Symbol("k", COUNTER[] += 1)
    COUNTER[] % PARTS == PART || return
    rs = [Symbol("r", i) for i in 1:length(cols)]
    params = [:($(rs[i])::Base.RefValue{$(eltype(cols[i]))}) for i in 1:length(cols)]
    args = Any[:($(rs[i])[]) for i in 1:length(cols)]
    lit === nothing || pushfirst!(args, QuoteNode(lit))
    if RUNTIME
        # through a value in a global that isn't constant: nothing is known of it, and rc1 calls its C version
        Core.eval(FZ, :(global VALUE = Core.Intrinsics.$name))
        call = Expr(:call, :VALUE, args...)
    else
        call = Expr(:call, GlobalRef(Core.Intrinsics, name), args...)
    end
    f = Core.eval(FZ, :(@noinline $fname($(params...)) = $call))
    GROUPS[] += 1
    str(OUT, String(name))
    write(OUT, UInt8(length(cols) + (lit !== nothing)))
    lit === nothing || write(OUT, 0x01, UInt16(INDEX[lit]))
    for c in cols
        T = eltype(c)
        if isprimitivetype(T)
            write(OUT, 0x00, UInt16(INDEX[T]))
        else
            write(OUT, 0x01, UInt16(INDEX[c[1]]))
        end
    end
    write(OUT, UInt32(n))
    refs = map(c -> Ref{eltype(c)}(c[1]), Tuple(cols))
    Base.invokelatest(drive, f, refs, Tuple(cols), n)
end

column(T, xs) = T[value(T, x) for x in xs]
count_for(combos; per_row = 20000, least = 2500) = ceil(Int, max(least, per_row / combos) * SCALE)

function binary_cols(T, n)
    xs = [pattern(T) for _ in 1:n]
    ys = T in FLOATS ? [rand(RNG) < 0.15 ? wrap(x + rand(RNG, -1:1) + rand(RNG, 0:1) * (big(1) << (nbits(T) - 1)), nbits(T)) : float_pattern(T) for x in xs] :
         [int_near(x, nbits(T)) for x in xs]
    column(T, xs), column(T, ys)
end

# ---- Integers

const INT_UNARY = (:neg_int, :not_int, :ctpop_int, :ctlz_int, :cttz_int, :bswap_int)
const INT_BINARY = (:add_int, :sub_int, :mul_int, :sdiv_int, :udiv_int, :srem_int, :urem_int, :and_int, :or_int, :xor_int,
                    :flipsign_int, :eq_int, :ne_int, :slt_int, :ult_int, :sle_int, :ule_int,
                    :checked_sadd_int, :checked_uadd_int, :checked_ssub_int, :checked_usub_int, :checked_smul_int,
                    :checked_umul_int, :checked_sdiv_int, :checked_udiv_int, :checked_srem_int, :checked_urem_int)

function integers()
    for name in INT_UNARY, T in vcat(INTS, Any[Float64, Float32, Ptr{Int8}])
        nb = count_for(length(INTS) + 3)
        name === :bswap_int && (T === Bool ? 8 : nbits(T)) % 16 != 0 && (nb = 3)
        group(name, nothing, column(T, [pattern(T) for _ in 1:nb]))
    end
    for name in INT_BINARY
        for T in vcat(INTS, Any[Float64, Ptr{Int8}])
            checked = startswith(String(name), "checked_")
            checked && T in (Float64, Ptr{Int8}) && continue
            group(name, nothing, binary_cols(T, count_for(length(INTS)))...)
        end
    end
    for name in (:shl_int, :lshr_int, :ashr_int), T in vcat(INTS, Any[Float64])
        n = nbits(T === Bool ? Int8 : T)
        for A in unique(Any[T, UInt64, Int64, UInt8, Bool, UInt128, I256])
            c = count_for(6 * length(INTS); least = 600)
            amounts = [rand(RNG) < 0.7 ? wrap(big(rand(RNG, 0:n+2)), A === Bool ? 1 : nbits(A)) : pattern(A) for _ in 1:c]
            group(name, nothing, column(T, [pattern(T) for _ in 1:c]), column(A, amounts))
        end
    end
    for name in (:add_ptr, :sub_ptr), P in PTRS
        c = count_for(2; per_row = 20000)
        group(name, nothing, column(P, [int_pattern(64) for _ in 1:c]), column(UInt64, [int_pattern(64) for _ in 1:c]))
    end
end

# ---- Floats

function floats()
    for base in (:add_float, :sub_float, :mul_float, :div_float, :min_float, :max_float, :eq_float, :ne_float, :lt_float, :le_float),
        name in (base, Symbol(base, :_fast)), T in FLOATS
        # with fast-math flags, a NaN or an infinity is poison: rc1 gives the plain result on numbers only
        fast = endswith(String(name), "_fast")
        xs, ys = binary_cols(T, count_for(4; per_row = 40000))
        if fast
            keep = [i for i in eachindex(xs) if isfinite(f64(xs[i])) && isfinite(f64(ys[i]))]
            xs, ys = xs[keep], ys[keep]
        end
        group(name, nothing, xs, ys)
    end
    # `FAST_ALL=1`: the `_fast` ones on NaNs and infinities too, to see what rc1 does there
    if haskey(ENV, "FAST_ALL") || RUNTIME
        for base in (:add_float, :sub_float, :mul_float, :div_float, :min_float, :max_float, :eq_float, :ne_float, :lt_float, :le_float), T in FLOATS
            group(Symbol(base, :_fast), nothing, binary_cols(T, count_for(4))...)
        end
        for name in (:neg_float_fast, :sqrt_llvm_fast), T in FLOATS
            group(name, nothing, column(T, [float_pattern(T) for _ in 1:count_for(4)]))
        end
    end
    for name in (:copysign_float, :fpiseq), T in FLOATS
        group(name, nothing, binary_cols(T, count_for(4))...)
    end
    for name in (:neg_float, :neg_float_fast, :abs_float, :ceil_llvm, :floor_llvm, :trunc_llvm, :rint_llvm, :sqrt_llvm, :sqrt_llvm_fast), T in FLOATS
        xs = column(T, [float_pattern(T) for _ in 1:count_for(4; per_row = 64000)])
        name in (:neg_float_fast, :sqrt_llvm_fast) && (xs = filter(x -> isfinite(f64(x)) && (name === :neg_float_fast || !signbit(f64(x))), xs))
        group(name, nothing, xs)
    end
    for name in (:fma_float, :muladd_float), T in FLOATS
        c = count_for(4; per_row = 120000)
        e, m = fmt(T)
        xs = [float_pattern(T) for _ in 1:c]
        ys = [float_pattern(T) for _ in 1:c]
        zs = BigInt[]
        for i in 1:c
            if rand(RNG) < 0.4
                # near -x*y, where the second rounding would show
                p = f64(value(T, xs[i])) * f64(value(T, ys[i]))
                push!(zs, isfinite(p) ? near_value(rand(RNG, (-p, p, p * ldexp(1.0, -m - 1), 1.0, -1.0)), e, m) : float_pattern(T))
            else
                push!(zs, float_pattern(T))
            end
        end
        group(name, nothing, column(T, xs), column(T, ys), column(T, zs))
    end
end

# `a * b + c` where the product is near `c` or far below it, and near the subnormals: where one rounding shows
function fma_corners()
    for name in (:fma_float, :muladd_float), T in FLOATS
        e, m = fmt(T)
        bias = (1 << (e - 1)) - 1
        mant() = rand(RNG, (big(0), big(1), big(2), (big(1) << m) - 1, (big(1) << m) - 2, big(1) << (m - 1), rnd(m), rnd(m)))
        normal(k) = (big(rand(RNG, 0:1)) << (e + m)) + (big(clamp(k + bias, 0, 2bias)) << m) + mant()
        xs, ys, zs = BigInt[], BigInt[], BigInt[]
        for _ in 1:count_for(4; per_row = 80000)
            kx = rand(RNG, -bias:bias)
            r = rand(RNG, 1:4)
            ky = r == 1 ? rand(RNG, -bias-m-2:-bias+3) - kx : r == 2 ? rand(RNG, -bias+1:-bias+2m) - kx : rand(RNG, -2m:2m) - (r == 3 ? kx : 0)
            ky = clamp(ky, -bias, bias)
            x, y = normal(kx), normal(ky)
            p = f64(value(T, x)) * f64(value(T, y))
            s = rand(RNG, 1:4)
            z = s == 1 || !isfinite(p) ? normal(clamp(kx + ky + rand(RNG, -2:2), -bias, bias)) :
                s == 2 ? near_value(-p, e, m) :
                s == 3 ? wrap((big(rand(RNG, 0:1)) << (e + m)) + (big(clamp(kx + ky + rand(RNG, m-1:m+5) + bias, 0, 2bias)) << m) + rand(RNG, 0:1), e + m + 1) :
                         near_value(rand(RNG, (-p, p)) * ldexp(1.0, rand(RNG, (-m - 2, -m - 1, -m, -1, 1))), e, m)
            push!(xs, x); push!(ys, y); push!(zs, z)
        end
        group(name, nothing, column(T, xs), column(T, ys), column(T, zs))
    end
end

# ---- Conversions

function conversions()
    widen = Any[(Float16, Float32), (Float16, Float64), (BF, Float32), (BF, Float64), (Float32, Float64)]
    for (N, W) in widen
        group(:fpext, W, column(N, [float_pattern(N) for _ in 1:count_for(5; least = 8000)]))
        c = count_for(5; least = 20000)
        group(:fptrunc, N, column(W, [rand(RNG) < 0.6 ? halfway_pattern(W, N) : float_pattern(W) for _ in 1:c]))
    end
    ints = vcat(INTS, Any[UInt32, UInt16, UInt128, Char])
    for name in (:fptosi, :fptoui), F in FLOATS, T in vcat(ints, Any[Float32])
        group(name, T, column(F, [float_pattern(F) for _ in 1:count_for(4 * length(ints); least = 1500)]))
    end
    for name in (:sitofp, :uitofp), F in FLOATS, T in vcat(ints, Any[Float32])
        group(name, F, column(T, [pattern(T) for _ in 1:count_for(4 * length(ints); least = 2000)]))
    end
    srcs = vcat(ints, Any[Float32, Float64, Ptr{Int8}])
    for name in (:trunc_int, :zext_int, :sext_int)
        for A in srcs, T in vcat(ints, Any[Float64, Ptr{Nothing}])
            na = A === Bool ? 1 : nbits(A)
            nt = T === Bool ? 1 : nbits(T)
            valid = name === :trunc_int ? nt < na : nt > na
            (valid || A === T) || continue
            group(name, T, column(A, [pattern(A) for _ in 1:ceil(Int, (valid ? 400 : 3) * SCALE)]))
        end
    end
    pairs = Any[(Int64, Float64), (Float64, Int64), (Float32, Int32), (Int32, Float32), (Bool, Int8), (Int8, Bool), (UInt8, Bool),
                (Bool, UInt8), (UInt16, Float16), (BF, Int16), (Char, UInt32), (UInt32, Char), (Ptr{Int8}, Int64), (Int64, Ptr{Int8}),
                (Int128, UInt128), (I24, I24), (I256, I256), (I40, I40), (Int8, Int8)]
    for (A, T) in pairs
        group(:bitcast, T, column(A, [pattern(A) for _ in 1:ceil(Int, 2000 * SCALE)]))
    end
end

# ---- Errors and the rest

function others()
    for T in (Float16, Float32, Float64, Int64, BF)
        group(:have_fma, nothing, Any[T])
    end
    one(T) = column(T, [big(1)])
    str = Any["a"]
    obj(x) = Any[x]
    for name in (:add_int, :slt_int, :checked_sadd_int, :checked_sdiv_int, :add_float, :eq_float, :copysign_float, :fpiseq, :min_float)
        group(name, nothing, one(Int64), one(Int32))
        group(name, nothing, one(Float64), one(Float32))
        group(name, nothing, str, str)
        group(name, nothing, one(Int64), one(Int64))
    end
    for name in (:neg_int, :not_int, :ctpop_int, :bswap_int, :neg_float, :neg_float_fast, :abs_float, :sqrt_llvm, :sqrt_llvm_fast, :ceil_llvm, :floor_llvm, :trunc_llvm, :rint_llvm)
        group(name, nothing, str)
        group(name, nothing, one(Int64))
    end
    for name in (:shl_int, :lshr_int, :ashr_int)
        group(name, nothing, str, one(Int64))
        group(name, nothing, one(Int64), str)
    end
    for name in (:fma_float, :muladd_float)
        group(name, nothing, one(Float64), one(Float64), one(Float32))
        group(name, nothing, one(Int64), one(Int64), one(Int64))
        group(name, nothing, str, str, str)
    end
    for name in (:trunc_int, :sext_int, :zext_int, :sitofp, :uitofp, :fptosi, :fptoui, :fptrunc, :fpext)
        group(name, Int64, str)
        group(name, Integer, one(Int64))
        group(name, Ptr, one(Int64))
        group(name, nothing, obj(1), one(Int64))
        for (T, A) in ((Int64, Int8), (Int8, Int64), (Int64, Float64), (Float64, Int64), (Float32, Float16), (Float16, Float16),
                       (Int16, Float64), (Float64, Int32), (Float16, Float32), (Float64, Float64), (BF, Float16), (Float64, Bool))
            group(name, T, one(A))
        end
    end
    group(:bitcast, Float64, one(Int32))
    group(:bitcast, Int64, str)
    group(:bitcast, Integer, one(Float64))
    group(:bitcast, nothing, obj(1), one(Float64))
    group(:add_ptr, nothing, one(Int64), one(UInt64))
    group(:sub_ptr, nothing, column(Ptr{Int8}, [big(8)]), one(Int64))
    group(:have_fma, nothing, obj(1))
    for name in (:add_int, :neg_float, :fma_float, :bswap_int, :sext_int, :have_fma)
        group(name, nothing, one(Int64), one(Int64), one(Int64), one(Int64))
    end
    group(:add_int, nothing, one(Int64))
    group(:checked_sadd_int, nothing, one(Int64))
end

Base.invokelatest(integers)
Base.invokelatest(floats)
Base.invokelatest(fma_corners)
Base.invokelatest(conversions)
Base.invokelatest(others)
const TOTAL = position(OUT)
close(OUT)
println(stderr, GROUPS[], " groups, ", TOTAL >> 20, " MB of cases")
