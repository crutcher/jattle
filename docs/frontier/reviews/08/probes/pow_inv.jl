# A literal exponent against the same exponent known only at run time, on Float64: `x^-1` is `inv(x)`
# (`base/intfuncs.jl:479`), and `x^n` at n = -1 goes through `pow_body` (`base/special/pow.jl:126-152`).
# Usage: julia pow_inv.jl [N]     (default 10^6 inputs a row; see ../pow-inv.md)
include(joinpath(@__DIR__, "pow_copies.jl"))
using Random
setprecision(BigFloat, 2200)     # x and 1/x exact enough at both ends of the range

lit(x, ::Val{p}) where {p} = Base.literal_pow(^, x, Val(p))    # what `x^p` lowers to
@noinline run(x, n) = x^n
range_of(r) = !isfinite(r) ? "inf or nan" : iszero(r) ? "zero" : issubnormal(r) ? "subnormal" :
              abs(r) < 0x1p-969 ? "2^-1022 to 2^-969" : "normal"
ulps(r, ex) = Float64(abs(big(r) - ex) / big(eps(Float64(ex))))

function main(N)
    println("Julia ", VERSION, ", ", N, " inputs a row")
    gens = ["random bit patterns" => r -> reinterpret(Float64, rand(r, UInt64)),
            "uniform in 1/4 to 4" => r -> 0.25 + 3.75rand(r),
            "|x| from 2^969 to 2^1024" => r -> ldexp(1.0 + rand(r), rand(r, 969:1023)),
            "|x| from 2^1022 (1/x subnormal)" => r -> ldexp(1.0 + rand(r), rand(r, 1022:1023))]
    for (name, gen) in gens
        r = Xoshiro(793); d = Dict{String,Int}(); differ = 0; litbad = 0; runbad = 0; fmabad = 0; worst = 0.0; shown = 0; bin = Dict{Int,Int}()
        others = Dict(p => 0 for p in (-2, 0, 1, 2, 3))
        for _ in 1:N
            x = gen(r)
            a = lit(x, Val(-1)); b = run(x, -1)
            for (p, v) in ((-2, lit(x, Val(-2))), (0, lit(x, Val(0))), (1, lit(x, Val(1))), (2, lit(x, Val(2))), (3, lit(x, Val(3))))
                isequal(v, run(x, p)) || (others[p] += 1)
            end
            isequal(a, b) && continue
            differ += 1; k = range_of(a); d[k] = get(d, k, 0) + 1
            isequal(pb_fma(x, -1), a) || (fmabad += 1)
            e = exponent(a); bin[e] = get(bin, e, 0) + 1
            if isfinite(x) && !iszero(x)
                ex = 1 / big(x); cr = Float64(ex, RoundNearest)
                litbad += a != cr; runbad += b != cr; worst = max(worst, ulps(b, ex))
            end
            shown < 3 && (shown += 1; println("    ", repr(x), ": x^-1 = ", a, ", x^n = ", b))
        end
        println(name, ": differ ", differ, " ", d, "; of those, not the nearest Float64: inv ", litbad, ", x^n ", runbad,
                " (worst ", round(worst, digits = 4), " ulp); still differ with a fused last step (#917): ", fmabad)
        isempty(bin) || println("    by the exponent of 1/x: ", join(("2^$e: $(bin[e])" for e in sort!(collect(keys(bin)))), ", "))
        println("    other literals that differ from the run-time exponent: ", filter(p -> p.second > 0, others))
    end
    # Float16 on every bit pattern, Float32 on N: `x^n` widens, so nothing should differ
    r = Xoshiro(793)
    f16 = count(u -> (x = reinterpret(Float16, u); !isequal(lit(x, Val(-1)), run(x, -1))), typemin(UInt16):typemax(UInt16))
    f32 = count(_ -> (x = reinterpret(Float32, rand(r, UInt32)); !isequal(lit(x, Val(-1)), run(x, -1))), 1:N)
    println("Float16, all 65,536 patterns: differ ", f16, "; Float32, random bit patterns: differ ", f32)
end
main(isempty(ARGS) ? 10^6 : parse(Int, ARGS[1]))
