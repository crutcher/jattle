# Every elementary function of Base (but `sinc` and `cosc`, which ask for a `BigFloat`) on many arguments, as bits: run it on rc1 and on the kernel, and compare line by line.
# The arguments come from a small generator of its own, so that both sides have the same. ENV["SWEEP"]: which part of how many, and
# how many arguments for each function, as "1/8/2000".
const (PART, PARTS, COUNT) = parse.(Int, split(get(ENV, "SWEEP", "1/1/200"), '/'))
mutable struct Gen; s::UInt64; end
function word!(g::Gen)
    g.s = g.s +% 0x9e3779b97f4a7c15
    z = g.s
    z = (z ⊻ (z >> 30)) *% 0xbf58476d1ce4e5b9
    z = (z ⊻ (z >> 27)) *% 0x94d049bb133111eb
    z ⊻ (z >> 31)
end
# a number: usually of a size that people use, sometimes any bits at all
function number!(g::Gen, ::Type{T}) where {T}
    w = word!(g)
    k = w % 16
    u = Float64(w >> 11) * 0x1p-53
    x = k < 4 ? u : k < 8 ? 10u : k < 11 ? 1000u : k < 13 ? u * 1e-5 : k < 14 ? 1e10 * u : k < 15 ? 1 + u * 1e-6 : NaN
    x = w & 0x100 == 0 ? x : -x
    isnan(x) || return T(x)
    y = T === Float64 ? reinterpret(Float64, word!(g)) : T === Float32 ? reinterpret(Float32, word!(g) % UInt32) : reinterpret(Float16, word!(g) % UInt16)
    isnan(y) ? T(0.5) : y
end
bits(x::Float64) = isnan(x) ? "nan" : string(reinterpret(UInt64, x); base = 16)
bits(x::Float32) = isnan(x) ? "nan" : string(reinterpret(UInt32, x); base = 16)
bits(x::Float16) = isnan(x) ? "nan" : string(reinterpret(UInt16, x); base = 16)
bits(x::Tuple) = join(map(bits, x), ',')
bits(x::Integer) = string(x)
const ONE = Any[sin, cos, tan, asin, acos, atan, sec, csc, cot, sinh, cosh, tanh, asinh, acosh, atanh, sech, csch, coth, exp, exp2, exp10, expm1, log,
    log2, log10, log1p, sqrt, cbrt, sinpi, cospi, tanpi, sind, cosd, tand, asind, acosd, atand, deg2rad, rad2deg, inv, sincos,
    sincospi, significand, x -> x^3, x -> x^-2, x -> x^7, x -> x^0.5, x -> 2^x, x -> 1.7^x, x -> Base.literal_pow(^, x, Val(5)), x -> rem2pi(x, RoundNearest), x -> mod2pi(x),
    x -> rem2pi(x, RoundUp), x -> Base.Math.rem_pio2_kernel(Float64(x))[1]]
const TWO = Any[^, atan, hypot, log, rem, mod, (x, y) -> x^(Base.unsafe_trunc(Int, clamp(y, -200, 200))), (x, y) -> rem(x, y, RoundNearest), (x, y) -> ldexp(x, 7), copysign,
    (x, y) -> evalpoly(x, (y, x, 1.5, -0.3)), (x, y) -> x^(Base.unsafe_trunc(Int, clamp(y, -9, 9))), (x, y) -> hypot(x, y, 1.0), fld, cld, div]
name(i, j) = string(i == 1 ? "one " : "two ", j)
function sweep()
    n = 0
    for T in (Float64, Float32, Float16), (i, fs) in ((1, ONE), (2, TWO)), (j, f) in enumerate(fs)
        n += 1
        n % PARTS == PART - 1 || continue
        g = Gen(1000 * n)
        xs = T[number!(g, T) for _ in 1:COUNT]; ys = T[number!(g, T) for _ in 1:COUNT]
        for k in 1:COUNT
            x = xs[k]; y = ys[k]
            r = try
                bits(i == 1 ? f(x) : f(x, y))
            catch e
                string(nameof(typeof(e)))
            end
            println(T, ' ', name(i, j), ' ', bits(x), ' ', i == 2 ? bits(y) : "", ' ', r)
        end
    end
end
sweep()
