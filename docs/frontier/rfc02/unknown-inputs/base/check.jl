# Widen before taking magnitudes, so even abs(typemin(Int64)) fits.
using Random: Xoshiro

function check(a::Int64, b::Int64)
    x, y = abs(Int128(a)), abs(Int128(b))
    while y != 0
        x, y = y, rem(x, y)
    end
    if x <= typemax(Int64)
        @assert gcd(a, b) === Int64(x) (a, b, x)
        return false
    end
    m = typemin(Int64)
    @assert (a, b) in ((m, m), (0, m), (m, 0))
    parts = a == b ? ("gcd(", m, ", ", m, ") overflows") :
        ("checked arithmetic: cannot compute |x| for x = ", m, "::", Int64)
    try
        gcd(a, b)
    catch e
        @assert e isa OverflowError && e.msg isa LazyString
        @assert e.msg.parts === parts
        @assert !e.msg.compact && e.msg.str === nothing
        return true
    end
    error("expected overflow for ($a, $b)")
end

function main()
    # All ordered pairs of 50 words. Include both extrema, signs and adjacent values.
    p = Int64[1, 2, 3, 4, 5, 6, 7, 8, 12, 18, 24, 63, 64, 65, 1<<16, 1<<31, 1<<32,
              1<<48, 1<<60, (1<<62)-1, 1<<62, (1<<62)+1, typemax(Int64)-1, typemax(Int64)]
    words = [typemin(Int64); 0; p; -p]
    pairs = [(a, b) for a in words for b in words]
    rng = Xoshiro(20261226)
    for _ in 1:3750
        a, b = rand(rng, Int64), rand(rng, Int64)
        push!(pairs, (a, b), (b, a))
    end
    @assert length(pairs) == 10_000 && allunique(pairs)
    throws = sum(check(a, b) for (a, b) in pairs)
    @assert throws == 3
    println("Julia $VERSION gcd matched the Julia Int128 calculation on $(length(pairs)) pairs, including $throws expected overflows.")
end

main()
