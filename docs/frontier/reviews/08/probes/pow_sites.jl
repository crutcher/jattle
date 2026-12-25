# x^n against the three copies of pow_body (pow_copies.jl), on inputs from pow_model.py gen.
# Usage: julia pow_sites.jl INPUTS
include(joinpath(@__DIR__, "pow_copies.jl"))
function main(path)
    c = Dict{Symbol,Int}(); tot = 0
    for line in eachline(path)
        a, b = split(line); x = reinterpret(Float64, parse(UInt64, a)); n = parse(Int, b)
        n in (0, 1, 2) && continue
        tot += 1; r = x^n
        for (k, f) in ((:muladd, pb_muladd), (:fma, pb_fma), (:plain, pb_plain), (:Base_pow_body, Base.Math.pow_body), (:pow_int, (x,n)->Base.Math.pow_int(x,n,n)))
            isequal(f(x, n), r) || (c[k] = get(c, k, 0) + 1)
        end
    end
    println("inputs ", tot, "; mismatches against x^n: ", c)
end
main(ARGS[1])
